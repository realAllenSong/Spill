import Foundation

/// What one place says the latest release is.
public struct UpdateListing: Equatable, Sendable {
    public enum Source: String, Sendable { case github, mirror, modelscope }
    public var source: Source
    public var version: String
    public var zip: URL
    /// The checksum the download is held to. A listing without one is no use on its own.
    public var sha256: String?

    public init(source: Source, version: String, zip: URL, sha256: String?) {
        self.source = source
        self.version = version
        self.zip = zip
        self.sha256 = sha256
    }
}

/// The release to install and where to get it, best place first.
public struct UpdatePick: Equatable, Sendable {
    public struct Download: Equatable, Sendable {
        public var zip: URL
        public var sha256: String
    }
    public var version: String
    public var downloads: [Download]
}

/// Which update to take and from where: the updater's rules, without the network, so they can be tested.
///
/// Three places publish the same zip: GitHub Releases, a mirror at dl.entropinia.com, and ModelScope, whose servers are
/// in mainland China. All are asked and the newest version any of them lists wins, so a mirror that is behind never hides a release. Every download must match a
/// SHA-256; the app also checks that the new version is signed by the same developer before it puts it in.
public enum Updates {
    public static let githubAPI = URL(string: "https://api.github.com/repos/realAllenSong/Spill/releases/latest")!
    public static let mirrorManifest = URL(string: "https://dl.entropinia.com/spill/latest.json")!
    public static let modelscopeManifest = URL(string: "https://modelscope.cn/models/oulasong/Spill-Releases/resolve/master/latest.json")!
    public static let releasesPage = URL(string: "https://github.com/realAllenSong/Spill/releases/latest")!

    /// GitHub's releases/latest: the asset's own `digest` ("sha256:…") is its checksum.
    public static func github(_ data: Data) -> UpdateListing? {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = body["tag_name"] as? String, let version = version(tag),
              let assets = body["assets"] as? [[String: Any]],
              let asset = assets.first(where: { isZip($0["name"] as? String) }),
              let zip = (asset["browser_download_url"] as? String).flatMap(URL.init(string:)),
              zip.scheme == "https", zip.host == "github.com" else { return nil }
        let digest = (asset["digest"] as? String).flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil }
        return UpdateListing(source: .github, version: version, zip: zip, sha256: checksum(digest))
    }

    /// The mirror's latest.json: {"version", "assets": {name: {"url", "sha256"}}}.
    public static func mirror(_ data: Data) -> UpdateListing? { manifest(data, .mirror) { $0.host == "dl.entropinia.com" } }

    /// ModelScope's, the same with "tag" for the version. Its files must sit in Spill's own repo there.
    public static func modelscope(_ data: Data) -> UpdateListing? {
        manifest(data, .modelscope) { $0.host == "modelscope.cn" && $0.path.hasPrefix("/models/oulasong/Spill-Releases/") && !$0.path.contains("..") }
    }

    private static func manifest(_ data: Data, _ source: UpdateListing.Source, accepts: (URL) -> Bool) -> UpdateListing? {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = ((body["version"] ?? body["tag"]) as? String).flatMap(version),
              let assets = body["assets"] as? [String: [String: Any]],
              let asset = assets.first(where: { isZip($0.key) })?.value,
              let zip = (asset["url"] as? String).flatMap(URL.init(string:)), zip.scheme == "https", accepts(zip) else { return nil }
        return UpdateListing(source: source, version: version, zip: zip, sha256: checksum(asset["sha256"] as? String))
    }

    /// The newest version listed, from every place that has it. GitHub, the mirror, ModelScope; the other way round
    /// in mainland China.
    /// Nil when nobody vouches for the file with a checksum.
    public static func pick(_ listings: [UpdateListing], inChina: Bool) -> UpdatePick? {
        guard let newest = listings.map(\.version).max(by: { isNewer($1, than: $0) }) else { return nil }
        let same = listings.filter { !isNewer(newest, than: $0.version) }
        let order: [UpdateListing.Source] = inChina ? [.modelscope, .mirror, .github] : [.github, .mirror, .modelscope]
        let ordered = order.flatMap { source in same.filter { $0.source == source } }
        let shared = ordered.lazy.compactMap(\.sha256).first
        let downloads = ordered.compactMap { l in (l.sha256 ?? shared).map { UpdatePick.Download(zip: l.zip, sha256: $0) } }
        return downloads.isEmpty ? nil : UpdatePick(version: newest, downloads: downloads)
    }

    /// Newer than what runs, and not a version that was put back because it did not start.
    public static func shouldOffer(_ version: String, current: String, rolledBack: String?) -> Bool {
        guard isNewer(version, than: current) else { return false }
        return rolledBack.map { isNewer(version, than: $0) } ?? true
    }

    /// Mainland China, by the Mac's time zone (nothing is asked over the network for this).
    public static func inChina(timeZone: String) -> Bool {
        ["Asia/Shanghai", "Asia/Chongqing", "Asia/Chungking", "Asia/Harbin", "Asia/Urumqi", "Asia/Kashgar", "PRC"].contains(timeZone)
    }

    /// "0.10" is later than "0.9.1"; "0.3" is the same as "0.3.0".
    public static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Digits and dots only: the version becomes part of a folder name and of the swap script.
    private static func version(_ tag: String) -> String? {
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = v.split(separator: ".", omittingEmptySubsequences: false)
        return !parts.isEmpty && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } } ? v : nil
    }

    private static func isZip(_ name: String?) -> Bool { name.map { $0.hasPrefix("Spill-") && $0.hasSuffix(".zip") } ?? false }

    private static func checksum(_ s: String?) -> String? {
        s.map { $0.lowercased() }.flatMap { $0.count == 64 && $0.allSatisfy(\.isHexDigit) ? $0 : nil }
    }
}

/// Putting a new version in the place of the running one, with a way back.
public struct UpdateSwap: Sendable {
    /// The installed app, and the downloaded and checked one that replaces it.
    public var target: URL
    public var fresh: URL
    public var version: String
    /// Where the previous version is kept, with the notes the script and the new version leave each other.
    public var folder: URL
    /// The command that opens the app again, without the app's path; nil when it was quitting anyway.
    public var open: [String]?

    public init(target: URL, fresh: URL, version: String, folder: URL, open: [String]?) {
        self.target = target
        self.fresh = fresh
        self.version = version
        self.folder = folder
        self.open = open
    }

    public static func started(_ version: String, in folder: URL) -> URL { folder.appendingPathComponent("started-\(version)") }
    public static func rolledBack(in folder: URL) -> URL { folder.appendingPathComponent("rolled-back") }
    public static func previous(in folder: URL) -> URL { folder.appendingPathComponent("previous/Spill.app") }

    /// Waits for the running app to quit, keeps it as the previous version and moves the new one in. The new one must
    /// pass `--selfcheck`; when it is opened again it must also say it started within `patience` seconds. If anything
    /// fails, the previous version goes back (and is opened again), with a note so that this version is not
    /// offered a second time.
    public func script(waitFor pid: Int32, patience: Int = 60) -> String {
        func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let app = q(target.path), new = q(fresh.path), scratch = q(fresh.deletingLastPathComponent().path)
        let previous = q(Self.previous(in: folder).path), keep = q(Self.previous(in: folder).deletingLastPathComponent().path)
        let started = q(Self.started(version, in: folder).path), note = q(Self.rolledBack(in: folder).path)
        let binary = q(target.appendingPathComponent("Contents/MacOS/Spill").path)
        let reopen = open.map { ($0.map(q) + [app]).joined(separator: " ") } ?? ":"
        return """
        while /bin/kill -0 \(pid) 2>/dev/null; do /bin/sleep 0.2; done
        /bin/mkdir -p \(keep)
        /bin/rm -rf \(previous) \(started)
        failed() {
            /bin/rm -rf \(scratch)
            /bin/echo \(q(version)) > \(note)
            \(reopen)
            exit 1
        }
        back() {
            /bin/rm -rf \(app)
            /bin/mv \(previous) \(app)
            failed
        }
        /bin/mv \(app) \(previous) || failed
        /bin/mv \(new) \(app) || back
        /usr/bin/xattr -dr com.apple.quarantine \(app) 2>/dev/null
        /usr/bin/perl -e 'alarm 30; exec @ARGV' \(binary) --selfcheck >/dev/null 2>&1 || back
        /bin/rm -rf \(scratch)
        \(open == nil ? "exit 0" : """
        \(reopen)
        for i in $(/usr/bin/seq 1 \(patience)); do
            [ -e \(started) ] && exit 0
            /bin/sleep 1
        done
        /usr/bin/pkill -9 -f \(q("^" + NSRegularExpression.escapedPattern(for: target.appendingPathComponent("Contents/MacOS/Spill").path)))
        /bin/sleep 1
        back
        """)
        """
    }
}
