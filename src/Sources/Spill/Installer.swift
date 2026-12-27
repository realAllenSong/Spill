import AppKit
import SpillCore
import SwiftUI

/// Opened from the disk image, Downloads or the Desktop, Spill installs itself: it copies itself into Applications,
/// opens from there and clears away what it was opened from. The double-click was the yes, so nothing is asked;
/// only a failure shows a button. Left where it was, updates could not go in and nobody would find it again.
@MainActor
enum Installer {
    /// `SPILL_INSTALL_INTO=<folder>` tries all of it into that folder, from anywhere, and opens the result quietly.
    static let testFolder = ProcessInfo.processInfo.environment["SPILL_INSTALL_INTO"].map { URL(fileURLWithPath: $0, isDirectory: true) }

    static func needed() -> Bool {
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app", Bundle.main.bundleIdentifier == CLI.bundleID else { return false }
        if let testFolder { return app.deletingLastPathComponent().standardizedFileURL != testFolder.standardizedFileURL }
        return passingThrough(app)
    }

    static func passingThrough(_ app: URL) -> Bool {
        InstallPlace.isPassingThrough(app.path, home: NSHomeDirectory()) { volume in
            (try? URL(fileURLWithPath: volume).resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) ?? false
        }
    }

    /// Shows the window and runs until Spill is installed and open, or the window is closed.
    static func run() -> Never {
        let app = NSApplication.shared
        let model = InstallModel()
        if testFolder == nil {
            app.setActivationPolicy(.regular)
            let window = PaperWindow(InstallView(model: model), title: "Spill")
            window.onClose = { exit(0) }
            window.makeKeyAndOrderFront(nil)
            app.activate()
        } else {
            app.setActivationPolicy(.prohibited)
        }
        DispatchQueue.main.async { model.install() }
        app.run()
        exit(0)
    }

    enum Problem: Error { case space, damaged, copy(String) }

    static func folder() -> URL {
        if let testFolder { return testFolder }
        let shared = URL(fileURLWithPath: "/Applications", isDirectory: true)
        return FileManager.default.isWritableFile(atPath: shared.path) ? shared
            : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    }

    private static func version(_ app: URL) -> (version: String, build: String)? {
        // Read from the file: Bundle keeps an old answer for a path it has seen before.
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let v = info["CFBundleShortVersionString"] as? String else { return nil }
        return (v, info["CFBundleVersion"] as? String ?? "0")
    }

    static func install() async throws {
        let files = FileManager.default
        let source = Bundle.main.bundleURL, folder = folder()
        let target = folder.appendingPathComponent("Spill.app", isDirectory: true)
        guard let mine = version(source) else { throw Problem.damaged }
        let existing = InstallPlace.compare(installed: version(target), with: mine)
        if existing == .none || existing == .older {
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            let fresh = folder.appendingPathComponent(".Spill-installing-\(ProcessInfo.processInfo.processIdentifier).app", isDirectory: true)
            defer { try? files.removeItem(at: fresh) }
            if let room = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
               room < 50_000_000 { throw Problem.space }
            // The new copy is whole and checked before anything there is touched.
            do { try await Task.detached { _ = try Tool.run("/usr/bin/ditto", [source.path, fresh.path]) }.value } catch {
                throw Problem.copy(error.localizedDescription)
            }
            do { try await Task.detached { _ = try Tool.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path]) }.value } catch {
                throw Problem.damaged
            }
            await quitInstalled(target)
            do {
                if files.fileExists(atPath: target.path) { try files.trashItem(at: target, resultingItemURL: nil) }
                try files.moveItem(at: fresh, to: target)
            } catch { throw Problem.copy(error.localizedDescription) }
            // macOS has already checked this very app (it is running), so its copy opens without being asked about again.
            _ = try? await Task.detached { _ = try Tool.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target.path]) }.value
        }
        await openAndLeave(target)
    }

    /// Spill keeps nothing unsaved: asked to quit, and made to if it does not within 5 seconds.
    private static func quitInstalled(_ target: URL) async {
        let me = ProcessInfo.processInfo.processIdentifier
        let open = NSRunningApplication.runningApplications(withBundleIdentifier: CLI.bundleID)
            .filter { $0.processIdentifier != me && $0.bundleURL?.standardizedFileURL.path == target.standardizedFileURL.path }
        open.forEach { $0.terminate() }
        for _ in 0..<50 where open.contains(where: { !$0.isTerminated }) { try? await Task.sleep(for: .milliseconds(100)) }
        for app in open where !app.isTerminated { app.forceTerminate() }
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// Tells the installed copy that someone has just double-clicked their way to it, so it shows itself.
    static let installedFlag = "--installed"

    private static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Opens the installed Spill and stays until it is up, so the screen never goes empty in between; then the disk image
    /// is ejected, or the copy in Downloads goes to the Trash (two copies is how people open the wrong one).
    private static func openAndLeave(_ target: URL) async {
        let how = NSWorkspace.OpenConfiguration()
        // Always a new instance: this installer has the same bundle identifier, so asked to just open Spill, macOS
        // brings the installer itself forward and the installed copy never starts.
        how.createsNewApplicationInstance = true
        how.arguments = [installedFlag]
        var openAgain = "/usr/bin/open -n \(q(target.path)) --args \(installedFlag)"
        if testFolder != nil {
            how.activates = false
            how.environment = ["SPILL_QUIET": "1"].merging(ProcessInfo.processInfo.environment.filter { $0.key == "CFFIXED_USER_HOME" }) { a, _ in a }
            openAgain = "/usr/bin/open -g -n " + how.environment.map { "--env " + q("\($0.key)=\($0.value)") }.joined(separator: " ")
                + " \(q(target.path)) --args \(installedFlag)"
        }
        let opened = try? await NSWorkspace.shared.openApplication(at: target, configuration: how)
        for _ in 0..<60 where opened?.isFinishedLaunching == false && opened?.isTerminated == false { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(500))

        let from = original(Bundle.main.bundleURL).path
        var after = "while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.1; done\n"
        // Not taken on trust: macOS can end the first start of an app that was just put in place. Looked for by its path,
        // and opened again until it has been there twice in a row.
        let running = q("^" + NSRegularExpression.escapedPattern(for: target.appendingPathComponent("Contents/MacOS/Spill").path))
        after += "(seen=0; for pause in 1 1 2 4 8 15; do if /usr/bin/pgrep -f \(running) >/dev/null; then seen=$((seen+1)); [ $seen = 2 ] && exit; "
            + "else seen=0; \(openAgain); fi; /bin/sleep $pause; done) &\n"
        if let volume = InstallPlace.volume(of: from) {
            after += "for i in 1 2 3 4 5; do /usr/bin/hdiutil detach \(q(volume)) -quiet && break; /bin/sleep 1; done\n"
        } else if InstallPlace.isDownload(from, home: NSHomeDirectory()) {
            try? FileManager.default.trashItem(at: URL(fileURLWithPath: from), resultingItemURL: nil)
        }
        _ = try? Process.run(URL(fileURLWithPath: "/bin/bash"), arguments: ["-c", after])
    }

    /// Where the app really is when macOS runs it from its hidden copy (App Translocation).
    private static func original(_ app: URL) -> URL {
        guard app.path.contains("/AppTranslocation/"),
              let library = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY) else { return app }
        defer { dlclose(library) }
        guard let symbol = dlsym(library, "SecTranslocateCreateOriginalPathForURL") else { return app }
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        return (unsafeBitCast(symbol, to: Original.self)(app as CFURL, nil)?.takeRetainedValue() as URL?) ?? app
    }
}

@MainActor
final class InstallModel: ObservableObject {
    enum Phase: Equatable { case installing, done, failed(String) }
    @Published var phase: Phase
    init(_ phase: Phase = .installing) { self.phase = phase }

    func install() {
        phase = .installing
        Task {
            do {
                try await Installer.install()
                phase = .done
                exit(0)
            } catch Installer.Problem.space { fail(tr("There is not enough space on this Mac."))
            } catch Installer.Problem.damaged { fail(tr("This download is not complete. Download Spill again."))
            } catch Installer.Problem.copy(let why) { fail(trCouldNotCopy(why))
            } catch { fail(error.localizedDescription) }
        }
    }

    private func fail(_ text: String) {
        NSLog("Spill: not installed: %@", text)
        if Installer.testFolder != nil { exit(4) }
        phase = .failed(text)
    }
}

struct InstallView: View {
    @ObservedObject var model: InstallModel

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: Art.icon).resizable().frame(width: 104, height: 104).accessibilityHidden(true)
            Text(verbatim: "Spill").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.ink).padding(.top, 12)
            Text(line).font(.system(size: 13)).foregroundStyle(failed ? Color.seal : Color.muted)
                .multilineTextAlignment(.center).lineLimit(4).padding(.top, 6).padding(.horizontal, 32)
            Spacer(minLength: 12)
            if failed { SealButton(title: tr("Try Again")) { model.install() } } else { ProgressView().controlSize(.small).frame(height: 32) }
        }
        .padding(.top, 40).padding(.bottom, 28)
        .frame(width: 360, height: 310)
        .background(Color.paper)
    }

    private var failed: Bool { if case .failed = model.phase { true } else { false } }
    private var line: String {
        switch model.phase {
        case .installing: tr("Putting Spill in Applications…")
        case .done: tr("Opening Spill…")
        case .failed(let why): why
        }
    }
}
