import XCTest
@testable import SpillCore

final class UpdateTests: XCTestCase {
    let sum = String(repeating: "a", count: 64), other = String(repeating: "b", count: 64)

    func github(_ tag: String, digest: String?, host: String = "github.com") -> Data {
        let d = digest.map { ",\"digest\":\"sha256:\($0)\"" } ?? ""
        return Data("""
        {"tag_name":"\(tag)","assets":[{"name":"Spill-9.dmg","browser_download_url":"https://github.com/x.dmg"},
        {"name":"Spill-9.zip","browser_download_url":"https://\(host)/x/Spill-9.zip"\(d)}]}
        """.utf8)
    }
    func mirror(_ v: String, sha: String, host: String = "dl.entropinia.com") -> Data {
        Data("{\"version\":\"\(v)\",\"assets\":{\"Spill-9.zip\":{\"url\":\"https://\(host)/spill/Spill-9.zip\",\"sha256\":\"\(sha)\"}}}".utf8)
    }

    func testReadsBothPlaces() {
        let g = Updates.github(github("v0.3.1", digest: sum))
        XCTAssertEqual(g?.version, "0.3.1")
        XCTAssertEqual(g?.sha256, sum)
        XCTAssertEqual(Updates.mirror(mirror("0.3.1", sha: other))?.sha256, other)
    }

    func testRefusesOtherHostsAndOddVersions() {
        XCTAssertNil(Updates.github(github("v0.3.1", digest: sum, host: "example.com")))
        XCTAssertNil(Updates.mirror(mirror("0.3.1", sha: sum, host: "example.com")))
        XCTAssertNil(Updates.github(github("v0.3.1; rm -rf x", digest: sum)))
        XCTAssertNil(Updates.github(github("v../..", digest: sum)))
        XCTAssertNil(Updates.github(Data("not json".utf8)))
    }

    func testNewestWinsAndAStaleMirrorHidesNothing() {
        let g = Updates.github(github("v0.10.0", digest: sum))!, m = Updates.mirror(mirror("0.9.0", sha: other))!
        let pick = Updates.pick([m, g], inChina: true)
        XCTAssertEqual(pick?.version, "0.10.0")
        XCTAssertEqual(pick?.downloads.map(\.sha256), [sum])
    }

    func testOrderAndSharedChecksum() {
        let g = Updates.github(github("v0.3.1", digest: nil))!, m = Updates.mirror(mirror("0.3.1", sha: other))!
        XCTAssertEqual(Updates.pick([g, m], inChina: false)?.downloads.map(\.zip.host), ["github.com", "dl.entropinia.com"])
        XCTAssertEqual(Updates.pick([g, m], inChina: true)?.downloads.map(\.zip.host), ["dl.entropinia.com", "github.com"])
        XCTAssertEqual(Updates.pick([g, m], inChina: false)?.downloads.map(\.sha256), [other, other])
        XCTAssertNil(Updates.pick([g], inChina: false), "nobody vouches for the file")
    }

    func testModelScope() {
        let sha = String(repeating: "a", count: 64)
        func data(_ url: String) -> Data { Data(#"{"tag":"v0.3.1","assets":{"Spill-0.3.1.dmg":{"url":"x","sha256":"y"},"Spill-0.3.1.zip":{"url":"\#(url)","sha256":"\#(sha)"}}}"#.utf8) }
        let base = "https://modelscope.cn/models/oulasong/"
        let m = Updates.modelscope(data(base + "Spill-Releases/resolve/master/v0.3.1/Spill-0.3.1.zip"))
        XCTAssertEqual(m?.version, "0.3.1"); XCTAssertEqual(m?.sha256, sha)
        XCTAssertNil(Updates.modelscope(data(base + "Other/resolve/master/v0.3.1/Spill-0.3.1.zip")), "someone else's repo")
        let g = UpdateListing(source: .github, version: "0.3.1", zip: URL(string: "https://github.com/z")!, sha256: sha)
        let r = UpdateListing(source: .mirror, version: "0.3.1", zip: URL(string: "https://dl.entropinia.com/z")!, sha256: sha)
        XCTAssertEqual(Updates.pick([g, r, m!], inChina: true)?.downloads.map(\.zip.host), ["modelscope.cn", "dl.entropinia.com", "github.com"])
        XCTAssertEqual(Updates.pick([m!, r, g], inChina: false)?.downloads.map(\.zip.host), ["github.com", "dl.entropinia.com", "modelscope.cn"])
    }

    func testOffer() {
        XCTAssertTrue(Updates.shouldOffer("0.3.1", current: "0.3.0", rolledBack: nil))
        XCTAssertFalse(Updates.shouldOffer("0.3", current: "0.3.0", rolledBack: nil))
        XCTAssertFalse(Updates.shouldOffer("0.3.1", current: "0.3.0", rolledBack: "0.3.1"))
        XCTAssertTrue(Updates.shouldOffer("0.3.2", current: "0.3.0", rolledBack: "0.3.1"))
    }

    // MARK: The swap, on made-up apps in a temporary folder

    /// A stand-in app whose binary passes or fails the self-check, and says it started when opened (or does not).
    private func fakeApp(_ url: URL, name: String, check: Int, starts: URL?) throws {
        let bin = url.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let start = starts.map { "touch \"\($0.path)\"" } ?? ":"
        let file = bin.appendingPathComponent("Spill")
        try "#!/bin/sh\n[ \"$1\" = --selfcheck ] && exit \(check)\necho \(name) >> \"$(dirname \"$0\")/../../../opened\"\n\(start)\n"
            .write(to: file, atomically: true, encoding: .utf8)
        try name.write(to: url.appendingPathComponent("name"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    private func swap(check: Int, starts: Bool, reopen: Bool, missing: Bool = false) throws -> (now: String, opened: String, rolledBack: Bool, status: Int32) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("spill swap's \(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Spill.app"), fresh = root.appendingPathComponent("new/Spill.app")
        let folder = root.appendingPathComponent("Updates")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try fakeApp(target, name: "old", check: 0, starts: nil)
        if !missing { try fakeApp(fresh, name: "new", check: check, starts: starts ? UpdateSwap.started("2", in: folder) : nil) }
        // Stands in for /usr/bin/open: runs the app's binary.
        let opener = root.appendingPathComponent("open")
        try "#!/bin/sh\n\"$1/Contents/MacOS/Spill\"\n".write(to: opener, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: opener.path)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", UpdateSwap(target: target, fresh: fresh, version: "2", folder: folder, open: reopen ? [opener.path] : nil)
            .script(waitFor: 999_999, patience: 2)]
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        return (try String(contentsOf: target.appendingPathComponent("name"), encoding: .utf8),
                (try? String(contentsOf: root.appendingPathComponent("opened"), encoding: .utf8)) ?? "",
                FileManager.default.fileExists(atPath: UpdateSwap.rolledBack(in: folder).path), p.terminationStatus)
    }

    func testSwapPutsTheNewOneInAndOpensIt() throws {
        let r = try swap(check: 0, starts: true, reopen: true)
        XCTAssertEqual(r.now, "new"); XCTAssertEqual(r.opened, "new\n"); XCTAssertFalse(r.rolledBack); XCTAssertEqual(r.status, 0)
    }
    func testSwapOnQuitOpensNothing() throws {
        let r = try swap(check: 0, starts: false, reopen: false)
        XCTAssertEqual(r.now, "new"); XCTAssertEqual(r.opened, ""); XCTAssertFalse(r.rolledBack)
    }
    func testABrokenVersionIsPutBack() throws {
        let r = try swap(check: 3, starts: false, reopen: true)
        XCTAssertEqual(r.now, "old"); XCTAssertEqual(r.opened, "old\n"); XCTAssertTrue(r.rolledBack)
    }
    func testAVersionThatNeverSaysItStartedIsPutBack() throws {
        let r = try swap(check: 0, starts: false, reopen: true)
        XCTAssertEqual(r.now, "old"); XCTAssertEqual(r.opened, "new\nold\n"); XCTAssertTrue(r.rolledBack)
    }
    func testAMissingDownloadLeavesTheOldOne() throws {
        let r = try swap(check: 0, starts: true, reopen: true, missing: true)
        XCTAssertEqual(r.now, "old"); XCTAssertEqual(r.opened, "old\n"); XCTAssertTrue(r.rolledBack)
    }

    // MARK: Installing

    func testWhereItInstallsItselfFrom() {
        func passing(_ p: String, readOnly: Bool = true) -> Bool { InstallPlace.isPassingThrough(p, home: "/Users/me") { _ in readOnly } }
        XCTAssertTrue(passing("/Volumes/Spill/Spill.app"))
        XCTAssertFalse(passing("/Volumes/Backup/Spill.app", readOnly: false), "kept on an external drive")
        XCTAssertFalse(passing("/Volumes/Disk/Apps/Spill.app"))
        XCTAssertTrue(passing("/Users/me/Downloads/Spill.app"))
        XCTAssertTrue(passing("/private/var/folders/x/AppTranslocation/1/d/Spill.app"))
        XCTAssertTrue(passing("/Users/me/Desktop/Spill.app"))
        XCTAssertFalse(passing("/Users/me/Desktop/Spill/build/Spill.app"), "a developer's build")
        XCTAssertFalse(passing("/Applications/Spill.app"))
        XCTAssertFalse(passing("/Users/me/Applications/Spill.app"))
    }

    func testWhatIsInstalledAlready() {
        XCTAssertEqual(InstallPlace.compare(installed: nil, with: ("0.3.0", "10")), .none)
        XCTAssertEqual(InstallPlace.compare(installed: ("0.3.0", "10"), with: ("0.3.0", "10")), .same)
        XCTAssertEqual(InstallPlace.compare(installed: ("0.2.7", "9"), with: ("0.3.0", "10")), .older)
        XCTAssertEqual(InstallPlace.compare(installed: ("0.3.0", "9"), with: ("0.3.0", "10")), .older)
        XCTAssertEqual(InstallPlace.compare(installed: ("0.4.0", "11"), with: ("0.3.0", "10")), .newer)
    }

    func testWhatAppearsAtLaunch() {
        func look(_ seen: Bool, _ used: Bool, _ installed: Bool, _ news: Bool) -> FirstLook {
            FirstLook.decide(guideSeen: seen, usedBefore: used, installed: installed, hasNews: news)
        }
        XCTAssertEqual(look(false, false, true, false), .guide, "a new user")
        XCTAssertEqual(look(false, false, false, false), .guide, "a new user, from Homebrew")
        XCTAssertEqual(look(false, true, true, true), .guide, "had Spill before, double-clicked the download")
        XCTAssertEqual(look(false, true, false, true), .whatsNew, "updated by itself")
        XCTAssertEqual(look(true, true, true, false), .panel, "double-clicked the same version again")
        XCTAssertEqual(look(true, true, false, false), .nothing, "an ordinary login")
    }

    // MARK: What's new

    func testWhatsNewDecisions() {
        let all = ["0.3.1", "0.3.0", "0.2.7"].map { WhatsNew.Entry(version: $0, en: ["e\($0)"], zh: ["z\($0)"]) }
        func shown(_ seen: String?, _ now: String, used: Bool = true) -> [String] {
            WhatsNew.decide(lastSeen: seen, current: now, usedBefore: used, entries: all).entries.map(\.version)
        }
        XCTAssertEqual(shown(nil, "0.3.0", used: false), [], "a new install")
        XCTAssertEqual(shown(nil, "0.3.0"), ["0.3.0"], "from a version that did not remember")
        XCTAssertEqual(shown("0.2.7", "0.3.1"), ["0.3.1", "0.3.0"], "skipped versions are merged")
        XCTAssertEqual(shown("0.3.1", "0.3.1"), [])
        XCTAssertEqual(WhatsNew.decide(lastSeen: "0.3.1", current: "0.3.0", usedBefore: true, entries: all).record, "0.3.1")
    }

    func testBundledWhatsNewMatchesTheChangelogs() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func read(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        let en = WhatsNew.parse(try read("CHANGELOG.md")), zh = WhatsNew.parse(try read("CHANGELOG.zh.md"))
        let bundled = try JSONDecoder().decode([WhatsNew.Entry].self, from: Data(try read("Resources/WhatsNew.json").utf8))
        XCTAssertEqual(bundled.map(\.version), en.map(\.version))
        XCTAssertEqual(bundled.map(\.en), en.map(\.lines))
        XCTAssertEqual(bundled.map(\.zh), zh.map(\.lines))
        for e in bundled { XCTAssertEqual(e.en.count, e.zh.count, "\(e.version) says different things in the two languages") }
    }

    // MARK: Welcome

    func testWelcomeByHand() {
        var f = WelcomeFlow()
        XCTAssertTrue(f.forward()); XCTAssertEqual(f.step, .drag)
        f.did(.click); XCTAssertEqual(f.step, .drag, "out of turn")
        f.did(.drag); XCTAssertEqual(f.step, .open); XCTAssertTrue(f.isTucked); XCTAssertFalse(f.panelIsOpen)
        f.did(.open); XCTAssertEqual(f.step, .click); XCTAssertTrue(f.panelIsOpen)
        f.did(.click); XCTAssertEqual(f.step, .click); XCTAssertTrue(f.menuIsOpen); XCTAssertFalse(f.panelIsOpen)
        XCTAssertTrue(f.forward()); XCTAssertEqual(f.page, .permissions)
    }

    func testWelcomeWithContinueOnlyAndBack() {
        var f = WelcomeFlow(), seen: [WelcomeFlow] = [f]
        while f.forward() { seen.append(f) }
        XCTAssertEqual(f.step, .settings)
        XCTAssertEqual(seen.count, 7)
        for expected in seen.dropLast().reversed() { f.back(); XCTAssertEqual(f, expected) }
        f.back(); XCTAssertEqual(f, WelcomeFlow(), "nothing before the first")
    }
}
