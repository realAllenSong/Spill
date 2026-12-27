import AppKit
import SpillCore
import SwiftUI

/// `spill soak --seconds 60`: opens and closes what people open and close, hundreds of times, in the build that ships,
/// and reports what only repetition shows. `scripts/soak.py` runs it and decides whether the numbers are fine.
///
/// It disturbs nobody: every window sits far outside every display and never takes the keyboard, the items are samples,
/// the menu bar is only read (no pictures, so no recording indicator), and no setting is written.
@MainActor
final class Soak {
    /// The panel people see, away from every display and without the keyboard.
    private final class FarPanel: PanelWindow {
        override var canBecomeKey: Bool { false }
        override func makeKey() {}
        override func setFrame(_ r: NSRect, display: Bool) { super.setFrame(Self.away(r), display: display) }
        override func setFrame(_ r: NSRect, display: Bool, animate: Bool) { super.setFrame(Self.away(r), display: display, animate: animate) }
        private static func away(_ r: NSRect) -> NSRect { NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: r.size) }
    }

    private struct Weak { weak var window: NSWindow? }

    struct Sample: Encodable { var t: Double; var memoryMB: Double; var threads: Int; var files: Int; var ports: Int }

    struct Report: Encodable {
        var version: String
        var seed: UInt64
        var seconds = 0.0
        var stuck = ""
        var panels = 0, settings = 0, guides = 0, news = 0, reads = 0, launches = 0
        var notShown = 0, notClosed = 0, wrongHeight = 0, closeCalls = 0, emptyReads = 0, launchFailures = 0
        var slowestOpenS = 0.0, slowestReadS = 0.0, slowestQuitS = 0.0
        var windowsLeft = 0
        var samples: [Sample] = []
    }

    private var report: Report
    private var rng: SeededRandom
    private var windows: [Weak] = []
    private let library = Library.demo()
    private let started = Date()
    private let pulse = Pulse()

    private init(seed: UInt64) {
        report = Report(version: Updater.version, seed: seed)
        rng = SeededRandom(seed: seed)
    }

    /// Around the 0.18 s the panel takes to close: shut while it is still opening, open again while it is still closing.
    private static let holds = [0.0, 0.03, 0.1, 0.17, 0.19, 0.3, 0.5]

    static func run(seconds: Double, seed: UInt64) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let soak = Soak(seed: seed)
        soak.pulse.watch(limit: 10) { doing in
            // The main thread hangs, so only what does not need it: say where, and leave.
            print("{\"stuck\": \"\(doing)\"}")
            fflush(stdout)
            _exit(3)
        }
        Task { @MainActor in
            await soak.go(seconds)
            CLI.printJSON(soak.report)
            exit(0)
        }
        app.run()
        exit(1)
    }

    private func go(_ seconds: Double) async {
        var next = 0.0
        while Date().timeIntervalSince(started) < seconds {
            for _ in 0..<4 { await panel() }
            await settings()
            await paper()
            await read()
            let t = Date().timeIntervalSince(started)
            if t >= next { report.samples.append(Usage.now(at: t)); next = t + 1 }
        }
        for _ in 0..<3 { await launch() }
        await pause(2)
        report.windowsLeft = windows.filter { $0.window != nil }.count
        report.samples.append(Usage.now(at: Date().timeIntervalSince(started)))
        report.seconds = Date().timeIntervalSince(started)
    }

    private func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    /// Open, let items come and go while it is open, close; sometimes before either has finished.
    private func panel() async {
        pulse.now("panel")
        guard let screen = NSScreen.screens.first else { return }
        library.setSamples(Int.random(in: 0...26, using: &rng))
        let notch = Bool.random(using: &rng) ? CGRect(x: screen.frame.midX - 100, y: screen.frame.maxY - 32, width: 200, height: 32) : nil
        let window = FarPanel()
        windows.append(Weak(window: window))
        let t = Date()
        window.show(library: library, anchorX: notch == nil ? screen.frame.midX : nil, notch: notch, on: screen,
                    pick: { _, _ in }, dragOut: { _ in }, close: {}, openSettings: {}, fix: { _ in })
        report.slowestOpenS = max(report.slowestOpenS, Date().timeIntervalSince(t))
        if !window.isOpen { report.notShown += 1 }
        let hold = Self.holds.randomElement(using: &rng)!
        await pause(hold / 2)
        library.setSamples(Int.random(in: 0...26, using: &rng))
        await pause(hold / 2)
        if hold >= 0.5, let view = window.contentView, abs(view.fittingSize.height - window.frame.height) > 1 { report.wrongHeight += 1 }
        window.hide()
        if Bool.random(using: &rng) { window.hide() }   // a second click while it closes
        if Bool.random(using: &rng) { await pause(0.25); if window.isVisible { report.notClosed += 1 } }
        window.orderOut(nil)                            // as the app does before it makes the next one
        report.panels += 1
    }

    /// Settings on every page. Not `SettingsWindow` itself: that one saves its place in the user's settings.
    private func settings() async {
        for page in SettingsPage.allCases {
            pulse.now("settings \(page.rawValue)")
            let window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 760, height: 580), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let actions = SettingsActions(change: { _, _ in }, allowAccessibility: {}, allowScreenRecording: {})
            window.contentView = NSHostingView(rootView: SettingsView(library: library, actions: actions, page: page))
            windows.append(Weak(window: window))
            window.orderBack(nil)
            await pause(0.05)
            library.setSamples(Int.random(in: 1...26, using: &rng))
            await pause(0.05)
            window.close()
            report.settings += 1
        }
    }

    /// The guide and What's New: closing must report back exactly once.
    private func paper() async {
        pulse.now("guide")
        let step = WelcomeFlow.Step(rawValue: Int.random(in: 0...5, using: &rng)) ?? .language
        let guide = PaperWindow(WelcomeView(model: WelcomeModel(step: step, again: true)), title: "")
        await openAndClose(guide)
        report.guides += 1
        pulse.now("what's new")
        await openAndClose(PaperWindow(WhatsNewView(entries: WhatsNewStore.latest) {}, title: ""))
        report.news += 1
    }

    private func openAndClose(_ window: PaperWindow) async {
        windows.append(Weak(window: window))
        var calls = 0
        window.onClose = { calls += 1 }
        window.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        window.orderBack(nil)
        await pause(0.1)
        window.close()
        window.close()
        if calls != 1 { report.closeCalls += 1 }
    }

    /// The same read of the menu bar the app does, off the main thread, quick look and full read at once.
    private func read() async {
        pulse.now("reading the menu bar")
        let displays = Enumerator.displays(), t = Date()
        async let full = Task.detached { Enumerator.items(displays: displays).count }.value
        async let quick = Task.detached { Enumerator.items(withLabels: false, displays: displays).count }.value
        let counts = await (full, quick)
        report.slowestReadS = max(report.slowestReadS, Date().timeIntervalSince(t))
        if counts.0 == 0 || counts.1 == 0 { report.emptyReads += 1 }
        report.reads += 1
    }

    /// Another copy of this build starts without touching the menu bar, and quits when asked.
    private func launch() async {
        pulse.now("starting and quitting")
        guard let exe = Bundle.main.executableURL else { return }
        let p = Process()
        p.executableURL = exe
        p.environment = ProcessInfo.processInfo.environment.merging(["SPILL_QUIET": "1"]) { _, new in new }
        p.standardError = FileHandle.nullDevice
        report.launches += 1
        do { try p.run() } catch { report.launchFailures += 1; return }
        await pause(1.5)
        pulse.now("starting and quitting")
        let t = Date()
        let asked = NSRunningApplication(processIdentifier: p.processIdentifier)?.terminate() ?? false
        for _ in 0..<50 where p.isRunning { await pause(0.1) }
        report.slowestQuitS = max(report.slowestQuitS, Date().timeIntervalSince(t))
        if !asked || p.isRunning || p.terminationReason != .exit || p.terminationStatus != 0 { report.launchFailures += 1 }
        if p.isRunning { p.terminate() }
    }
}

/// Notices from another thread that the main one has stopped moving.
private final class Pulse: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date()
    private var doing = "starting"

    func now(_ what: String) { lock.withLock { last = Date(); doing = what } }

    func watch(limit: Double, stuck: @escaping @Sendable (String) -> Void) {
        Thread.detachNewThread { [self] in
            while true {
                Thread.sleep(forTimeInterval: 0.5)
                let (since, what) = lock.withLock { (last, doing) }
                if Date().timeIntervalSince(since) > limit { stuck(what) }
            }
        }
    }
}

private enum Usage {
    static func now(at t: Double) -> Soak.Sample {
        Soak.Sample(t: (t * 10).rounded() / 10, memoryMB: memoryMB(), threads: threads(), files: files(), ports: ports())
    }

    /// What Activity Monitor shows as Memory.
    static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let ok = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return ok == KERN_SUCCESS ? (Double(info.phys_footprint) / 1_048_576 * 10).rounded() / 10 : 0
    }

    static func threads() -> Int {
        var list: thread_act_array_t?, count: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return 0 }
        for i in 0..<Int(count) { mach_port_deallocate(mach_task_self_, list[i]) }
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)), vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
        return Int(count)
    }

    static func files() -> Int { (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0 }

    static func ports() -> Int {
        var names: mach_port_name_array_t?, types: mach_port_type_array_t?
        var n: mach_msg_type_number_t = 0, m: mach_msg_type_number_t = 0
        guard mach_port_names(mach_task_self_, &names, &n, &types, &m) == KERN_SUCCESS, let names, let types else { return 0 }
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: names)), vm_size_t(Int(n) * MemoryLayout<mach_port_name_t>.stride))
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: types)), vm_size_t(Int(m) * MemoryLayout<mach_port_type_t>.stride))
        return Int(n)
    }
}
