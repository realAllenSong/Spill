import AppKit
import Security
import SpillCore

/// Quiet updates: a look shortly after launch and every six hours, the new version downloaded and checked in the
/// background (its SHA-256, Apple's seal and the same developer's signature), then a small "Restart to Update". Not
/// clicked, it goes in when Spill quits, or at the next launch after the Mac was restarted. The only thing Spill
/// ever uses the network for; Settings, General turns it off.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate, downloading(String), ready(String), installing(String)
        /// Newer, but this copy cannot replace itself (not signed by the developer, or in a folder it may not write to).
        case manual(String)
        case offline, failed(String)
    }

    static let shared = Updater()
    static let automaticKey = "autoUpdate"
    private static let rolledBackKey = "updateRolledBack"

    @Published private(set) var state: State = .idle
    private var staged: UpdateSwap?
    private var loop: Task<Void, Never>?

    static var version: String { info("CFBundleShortVersionString") ?? "0" }
    static func info(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
    static var automatic: Bool { UserDefaults.standard.object(forKey: automaticKey) as? Bool ?? true }
    /// A version was put back because it did not start.
    private static var rolledBack: String? { UserDefaults.standard.string(forKey: rolledBackKey) }

    private static var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Spill/Updates", isDirectory: true)
    }
    private static var downloads: URL { folder.appendingPathComponent("downloaded", isDirectory: true) }

    /// `SPILL_UPDATE_FEED=<file.json>` tries an update from files on this Mac: {"version", "zip", "sha256"}. The checksum
    /// and the signature are checked all the same.
    private static let testFeed: URL? = ProcessInfo.processInfo.environment["SPILL_UPDATE_FEED"].map { URL(fileURLWithPath: $0) }

    // MARK: Looking

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.testFeed == nil ? 10 : 1))
            while !Task.isCancelled {
                if Self.automatic { await self?.check() }
                try? await Task.sleep(for: .seconds(6 * 3600), tolerance: .seconds(600))
            }
        }
    }

    /// Asks all three places at once, and downloads a newer version straight away.
    func check() async {
        switch state {
        case .checking, .downloading, .ready, .installing: return
        default: break
        }
        state = .checking
        async let github = Self.fetch(Self.testFeed ?? Updates.githubAPI)
        async let mirror = Self.testFeed == nil ? Self.fetch(Updates.mirrorManifest) : nil
        async let modelscope = Self.testFeed == nil ? Self.fetch(Updates.modelscopeManifest) : nil
        let listings = [(await github).flatMap { Self.testFeed == nil ? Updates.github($0) : Self.testListing($0) },
                        (await mirror).flatMap(Updates.mirror), (await modelscope).flatMap(Updates.modelscope)].compactMap { $0 }
        guard !listings.isEmpty else { state = .offline; return }
        guard let pick = Updates.pick(listings, inChina: Updates.inChina(timeZone: TimeZone.current.identifier)),
              Updates.shouldOffer(pick.version, current: Self.version, rolledBack: Self.rolledBack) else { state = .upToDate; return }
        guard Self.canSwap else { state = .manual(pick.version); return }
        await download(pick)
    }

    private static func testListing(_ data: Data) -> UpdateListing? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let v = o["version"], let zip = o["zip"].map({ URL(fileURLWithPath: $0) }) else { return nil }
        return UpdateListing(source: .github, version: v, zip: zip, sha256: o["sha256"])
    }

    private static func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Spill-Updater", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request), arrived(response) else { return nil }
        return data
    }

    private static func arrived(_ response: URLResponse) -> Bool {
        response.url?.isFileURL == true ? testFeed != nil : (response as? HTTPURLResponse)?.statusCode == 200
    }

    /// Keeps nothing: no cookies, no cache.
    private static let session = URLSession(configuration: .ephemeral)

    // MARK: Getting it

    private struct Problem: Error { var text: String }

    private func download(_ pick: UpdatePick) async {
        state = .downloading(pick.version)
        let folder = Self.downloads.appendingPathComponent(pick.version, isDirectory: true)
        do {
            var last = Problem(text: tr("The download did not arrive."))
            for source in pick.downloads {
                guard let (file, response) = try? await Self.session.download(from: source.zip),
                      Self.arrived(response) else { continue }
                do {
                    try? FileManager.default.removeItem(at: Self.downloads)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let zip = folder.appendingPathComponent("Spill.zip")
                    try FileManager.default.moveItem(at: file, to: zip)
                    let app = folder.appendingPathComponent("Spill.app")
                    try await Task.detached(priority: .utility) {
                        guard try Tool.sha256(zip) == source.sha256 else { throw Problem(text: tr("The download was damaged.")) }
                        try Tool.run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
                        try? FileManager.default.removeItem(at: zip)
                    }.value
                    try await Self.verify(app, version: pick.version)
                    staged = swap(to: app, version: pick.version)
                    state = .ready(pick.version)
                    NSLog("Spill: version %@ is downloaded and checked", pick.version)
                    if Self.testFeed != nil, AppDelegate.quiet { restart() }
                    return
                } catch let p as Problem { last = p } catch { last = Problem(text: error.localizedDescription) }
            }
            throw last
        } catch {
            try? FileManager.default.removeItem(at: Self.downloads)
            state = .failed((error as? Problem)?.text ?? error.localizedDescription)
            NSLog("Spill: update to %@ failed: %@", pick.version, (error as? Problem)?.text ?? error.localizedDescription)
        }
    }

    /// Whole, signed by the same developer as the running app, and the version it says it is.
    private static func verify(_ app: URL, version: String) async throws {
        try await Task.detached(priority: .utility) {
            do { try Tool.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) } catch {
                throw Problem(text: tr("The new version is not signed the way this one is."))
            }
        }.value
        let bundle = Bundle(url: app)
        guard let team = teamIdentifier(Bundle.main.bundleURL), teamIdentifier(app) == team,
              bundle?.bundleIdentifier == CLI.bundleID, bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version
        else { throw Problem(text: tr("The new version is not signed the way this one is.")) }
    }

    /// The developer team that signed an app; nil for an unsigned or ad-hoc signed one.
    static func teamIdentifier(_ app: URL) -> String? {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    private static var canSwap: Bool {
        let app = Bundle.main.bundleURL
        return teamIdentifier(app) != nil && !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.path)
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    // MARK: Putting it in

    private func swap(to app: URL, version: String) -> UpdateSwap {
        var open = ["/usr/bin/open"]
        if AppDelegate.quiet {
            open += ["-g", "-n"]
            for name in ["SPILL_QUIET", "CFFIXED_USER_HOME"] {
                if let value = ProcessInfo.processInfo.environment[name] { open += ["--env", "\(name)=\(value)"] }
            }
        }
        return UpdateSwap(target: Bundle.main.bundleURL, fresh: app, version: version, folder: Self.folder, open: open)
    }

    private func run(_ swap: UpdateSwap) throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", swap.script(waitFor: ProcessInfo.processInfo.processIdentifier)]
        try p.run()
        staged = nil
    }

    /// "Restart to Update".
    func restart() {
        guard let staged, case .ready(let version) = state else { return }
        do {
            try run(staged)
            state = .installing(version)
            NSApp.terminate(nil)
        } catch { state = .failed(error.localizedDescription) }
    }

    /// Spill is quitting with a new version waiting. Not when the Mac is shutting down: a script cut off half way could
    /// leave no app at all; it then goes in at the next launch.
    func installOnQuit(shuttingDown: Bool) {
        guard var swap = staged, !shuttingDown, Self.automatic else { return }
        swap.open = nil
        try? run(swap)
    }

    var hasLeftover: Bool { Self.leftover != nil }

    private static var leftover: String? {
        guard automatic, let name = (try? FileManager.default.contentsOfDirectory(atPath: downloads.path))?.first(where: { !$0.hasPrefix(".") }),
              Updates.shouldOffer(name, current: version, rolledBack: rolledBack), canSwap else { return nil }
        return name
    }

    /// At launch, before anything is drawn: a version downloaded earlier and left behind by a shutdown goes in now.
    /// True when Spill is about to quit for it.
    func installLeftover() async -> Bool {
        guard let name = Self.leftover else { return false }
        let app = Self.downloads.appendingPathComponent("\(name)/Spill.app")
        guard (try? await Self.verify(app, version: name)) != nil else { return false }
        staged = swap(to: app, version: name)
        state = .ready(name)
        restart()
        if case .installing = state { return true }
        return false
    }

    /// Spill is up: the swap that brought this version stops waiting to undo itself. Reads what a rollback left, too.
    static func launched() {
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let mine = UpdateSwap.started(version, in: folder)
        for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where old.lastPathComponent.hasPrefix("started-") && old.lastPathComponent != mine.lastPathComponent { try? files.removeItem(at: old) }
        try? Data().write(to: mine)
        let note = UpdateSwap.rolledBack(in: folder)
        if let bad = (try? String(contentsOf: note, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines), !bad.isEmpty {
            UserDefaults.standard.set(bad, forKey: rolledBackKey)
            shared.state = .failed(trRolledBack(bad, version))
            NSLog("Spill: version %@ did not start; back on %@", bad, version)
        }
        try? files.removeItem(at: note)
    }

    /// `Spill --selfcheck`: the swap runs the new version this way before it trusts it. Getting here means it loads; what
    /// it needs from its bundle must be there as well.
    static func selfCheck() -> Int32 {
        WhatsNewStore.bundled.isEmpty || info("CFBundleShortVersionString") == nil ? 3 : 0
    }
}

/// Small command line tools of macOS.
enum Tool {
    struct Failed: LocalizedError { var text: String; var errorDescription: String? { text } }

    @discardableResult
    static func run(_ path: String, _ arguments: [String]) throws -> String {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = out
        p.standardError = out
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Failed(text: text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return text
    }

    static func sha256(_ file: URL) throws -> String { String(try run("/usr/bin/shasum", ["-a", "256", file.path]).prefix(64)) }
}
