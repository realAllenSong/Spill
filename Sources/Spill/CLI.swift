import AppKit
import ServiceManagement
import SpillCore

/// `spill list|show|click|doctor`. The same binary is the app; with no command it runs the menu bar app.
enum CLI {
    static let bundleID = "com.entropinia.spill"
    static let showNote = Notification.Name("com.entropinia.spill.show")
    static let clickNote = Notification.Name("com.entropinia.spill.click")
    static let settingsNote = Notification.Name("com.entropinia.spill.settings")
    static let placeNote = Notification.Name("com.entropinia.spill.place")

    static let usage = """
    spill: every menu bar item, even the ones behind the notch.

      spill list [--json]          list all menu bar items and where they are
      spill show                   open the Spill panel (starts the app if needed)
      spill settings               open the settings window
      spill login on|off|status    open Spill at login
      spill click <id|name> [--right]
                                   open an item's menu as if clicked in the menu bar
      spill place <id|name> menubar|spill|hidden [--before <id|name>]
                                   choose where an item lives (the app moves it); --before puts it
                                   back in the menu bar just left of that item
      spill doctor [--json]        permissions and conflicts
      spill render <out.png> [--panel|--settings] [--page items|general|about] [--light|--dark] [--island] [--demo]
      spill render <out.png> --welcome|--whatsnew|--install
                                   draw the panel or the settings window (--demo: generic sample items) into an image (nothing appears on screen)
      spill                        run the menu bar app

    Hotkey: Control-Option-Space. Or click Spill's icon, or click the notch.
    """

    /// Returns an exit code, or nil to run the app.
    static func run(_ args: [String]) -> Int32? {
        guard let cmd = args.first else { return nil }
        let json = args.contains("--json")
        switch cmd {
        case "list":
            let snap = Enumerator.snapshot()
            if json { printListJSON(snap) } else { printTable(snap) }
            return 0
        case "doctor":
            let snap = Enumerator.snapshot()
            if json {
                struct Doctor: Encodable { var accessibility: Bool; var screenRecording: Bool; var otherBarManagers: [String] }
                printJSON(Doctor(accessibility: snap.permissions.accessibility, screenRecording: snap.permissions.screenRecording,
                                 otherBarManagers: snap.otherBarManagers))
            } else {
                print("Accessibility:    \(snap.permissions.accessibility ? "granted" : "missing (needed to open hidden items)")")
                print("Screen Recording: \(snap.permissions.screenRecording ? "granted" : "missing (icons fall back to app icons)")")
                print("Other bar managers running: \(snap.otherBarManagers.isEmpty ? "none" : snap.otherBarManagers.joined(separator: ", "))")
                print("Note: permissions are per app; the CLI reports the terminal's, the app reports its own.")
            }
            return 0
        case "show":
            post(showNote, [:])
            return 0
        case "settings":
            post(settingsNote, [:])
            return 0
        case "login":
            // spill login on|off|status: start Spill when you log in (the same switch as Settings > General).
            let service = SMAppService.mainApp
            do {
                switch args.dropFirst().first {
                case "on": try service.register()
                case "off": try service.unregister()
                default: break
                }
            } catch {
                fputs("could not change it: \(error.localizedDescription) (Spill must be in /Applications)\n", stderr)
                return 1
            }
            print(service.status == .enabled ? "Spill opens at login" : "Spill does not open at login")
            return 0
        case "place":
            guard args.count >= 3, let placement = Placement(rawValue: args[2] == "menubar" ? "menuBar" : args[2]) else {
                fputs("usage: spill place <id|name> menubar|spill|hidden\n", stderr)
                return 2
            }
            let items = Enumerator.items()
            let query = args[1]
            guard let match = items.first(where: { String($0.windowID) == query })
                ?? items.first(where: { $0.displayName.localizedCaseInsensitiveContains(query) }) else {
                fputs("no menu bar item matches \"\(query)\"\n", stderr)
                return 1
            }
            if match.isImmovable { fputs("\(match.displayName) is kept in the menu bar by macOS\n", stderr); return 1 }
            var info = ["windowID": String(match.windowID), "placement": placement.rawValue]
            if let i = args.firstIndex(of: "--before"), args.indices.contains(i + 1) {
                let q = args[i + 1]
                guard let next = items.first(where: { String($0.windowID) == q })
                    ?? items.first(where: { $0.displayName.localizedCaseInsensitiveContains(q) }) else {
                    fputs("no menu bar item matches \"\(q)\"\n", stderr)
                    return 1
                }
                info["before"] = String(next.windowID)
            }
            post(placeNote, info)
            print("asked Spill to put \(match.displayName) in \(placement == .menuBar ? "the menu bar" : placement.rawValue)")
            return 0
        case "click":
            guard args.count >= 2 else { fputs("usage: spill click <id|name> [--right]\n", stderr); return 2 }
            let query = args[1]
            let items = Enumerator.items()
            let match = items.first { String($0.windowID) == query }
                ?? items.first { $0.displayName.localizedCaseInsensitiveContains(query) }
            guard let match else { fputs("no menu bar item matches \"\(query)\"\n", stderr); return 1 }
            post(clickNote, ["windowID": String(match.windowID), "button": args.contains("--right") ? "right" : "left"])
            print("asked Spill to open \(match.displayName) (\(match.windowID))")
            return 0
        case "render":
            guard args.count >= 2 else { fputs("usage: spill render <out.png> [--panel|--settings] [--light|--dark] [--width N]\n", stderr); return 2 }
            let dark: Bool? = args.contains("--dark") ? true : (args.contains("--light") ? false : nil)
            var page = SettingsPage.items
            if let i = args.firstIndex(of: "--page"), args.indices.contains(i + 1),
               let match = SettingsPage.allCases.first(where: { $0.rawValue.lowercased() == args[i + 1] }) { page = match }
            do {
                try MainActor.assumeIsolated {
                    let library = args.contains("--demo") ? Library.demo() : Library()
                    if !args.contains("--demo") { library.refresh() }
                    let url = URL(fileURLWithPath: args[1])
                    if args.contains("--mouth") {
                        try Renderer.mouth(island: args.contains("--island"), swallowed: args.contains("--swallowed"), to: url)
                    } else if args.contains("--install") {
                        try Renderer.install(failed: args.contains("--failed"), dark: dark, to: url)
                    } else if args.contains("--whatsnew") {
                        try Renderer.whatsNew(dark: dark, to: url)
                    } else if args.contains("--welcome") {
                        // --step 0…5; --clicks "x,y x,y>x,y" clicks and drags there first (points from the top left).
                        func value(_ name: String) -> String? { args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
                        let clicks = presses(value("--clicks") ?? "")
                        let model = WelcomeModel(step: value("--step").flatMap(Int.init).flatMap(WelcomeFlow.Step.init(rawValue:)) ?? .language, again: true)
                        try Renderer.welcome(model, clicks: clicks, dark: dark, to: url)
                        print("step \(model.flow.step) done \(model.flow.done)")
                    } else if args.contains("--settings") {
                        let height = args.firstIndex(of: "--height").flatMap { args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil }
                        try Renderer.settings(library: library, page: page, dark: dark, height: height.map { CGFloat($0) } ?? 580, to: url)
                    } else {
                        try Renderer.panel(library: library, dark: dark, island: args.contains("--island"), to: url)
                    }
                }
                print(args[1])
                return 0
            } catch {
                fputs("render failed: \(error)\n", stderr)
                return 1
            }
        case "soak":
            // The release gate, not documented (scripts/soak.py): spill soak [--seconds N] [--seed N]
            if args.contains("--check") { return 0 }
            func number(_ name: String) -> Double? { args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil } }
            MainActor.assumeIsolated { Soak.run(seconds: number("--seconds") ?? 45, seed: UInt64(number("--seed") ?? 7)) }
        case "art":
            // Build tooling, not documented: spill art icon|iconset|glyph <out>
            guard args.count >= 3 else { fputs("usage: spill art icon|iconset|glyph <out>\n", stderr); return 2 }
            do {
                let out = URL(fileURLWithPath: args[2])
                switch args[1] {
                case "icon":
                    let px = args.firstIndex(of: "--size").flatMap { args.indices.contains($0 + 1) ? Int(args[$0 + 1]) : nil } ?? 1024
                    try Art.writeIconPNG(to: out, canvas: px)
                case "iconset": try Art.writeIconset(to: out)
                case "glyph": try Art.writeGlyphPreview(to: out)
                default: fputs("unknown art target \(args[1])\n", stderr); return 2
                }
                print(args[2])
                return 0
            } catch {
                fputs("art failed: \(error)\n", stderr)
                return 1
            }
        case "-h", "--help", "help":
            print(usage)
            return 0
        default:
            if cmd.hasPrefix("-") { return nil } // launch arguments from LaunchServices (-NSDocumentRevisions... etc.)
            fputs("unknown command \(cmd)\n\n\(usage)\n", stderr)
            return 2
        }
    }

    private static func presses(_ text: String) -> [(CGPoint, CGPoint)] {
        func point(_ s: Substring) -> CGPoint? {
            let n = s.split(separator: ",").compactMap { Double($0) }
            return n.count == 2 ? CGPoint(x: n[0], y: n[1]) : nil
        }
        var out: [(CGPoint, CGPoint)] = []
        for word in text.split(separator: " ") {
            let ends = word.split(separator: ">").compactMap(point)
            if let from = ends.first, let to = ends.last { out.append((from, to)) }
        }
        return out
    }

    /// Sends a request to the running app, starting it in the background if it is not running.
    static func post(_ name: Notification.Name, _ info: [String: String]) {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        if !running {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                fputs("Spill.app is not installed (build it with scripts/build-app.sh and open it once)\n", stderr)
                exit(1)
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            let done = DispatchSemaphore(value: 0)
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in done.signal() }
            _ = done.wait(timeout: .now() + 5)
            Thread.sleep(forTimeInterval: 1.0)
        }
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: info, deliverImmediately: true)
    }

    static func printJSON<T: Encodable>(_ value: T) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(value), let s = String(data: data, encoding: .utf8) { print(s) }
    }

    static func printListJSON(_ snap: Snapshot) {
        let stored = PlacementStore().all
        let enc = JSONEncoder()
        guard let data = try? enc.encode(snap), var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            printJSON(snap)
            return
        }
        var placements: [String: String] = [:]
        for item in snap.items { placements[String(item.windowID)] = Arrangement.effective(item, stored: stored).rawValue }
        object["placements"] = placements
        if let out = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
           let text = String(data: out, encoding: .utf8) { print(text) }
    }

    static func printTable(_ snap: Snapshot) {
        let stored = PlacementStore().all
        let tucked = Arrangement.panelItems(snap.items, stored: stored).count
        print("\(snap.items.count) menu bar items, \(snap.hiddenCount) out of reach, \(tucked) listed in Spill.")
        for item in snap.items {
            let state = item.state.rawValue.padding(toLength: 11, withPad: " ", startingAt: 0)
            let place = Arrangement.effective(item, stored: stored).rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)
            let id = String(item.windowID).padding(toLength: 6, withPad: " ", startingAt: 0)
            print("  \(id) \(state) \(place) x=\(Int(item.frame.minX))\tw=\(Int(item.frame.width))\t\(item.displayName)")
        }
        if !snap.otherBarManagers.isEmpty {
            print("Also running: \(snap.otherBarManagers.joined(separator: ", ")). Quit it before using Spill; both move items.")
        }
    }
}
