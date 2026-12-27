import AppKit
import SpillCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var divider: Divider?
    /// A fresh window every time the panel opens (see `show`).
    private var panel = PanelWindow()
    private let library = Library()
    private var settingsWindow: SettingsWindow?
    private var hotkey: Hotkey?
    private var monitors: [Any] = []
    private var dragWatcher: DragWatcher?
    private let hint = HintWindow()
    private let autosaveName = "SpillItem"
    private var checkTimer: Timer?
    /// Retakes the tucked items' pictures once a second while the panel is open.
    private var liveTimer: Timer?
    private var pendingCheck: DispatchWorkItem?
    /// Putting the menu bar right, moving an item and opening its menu: one after the other.
    private let turns = Turns()
    private var lastVisibleKeys: Set<String> = []
    private var lastSignature = ""
    /// Items already let out on the external display (see `Reconcile.Look.released`); empty on the notch.
    private var released: Set<CGWindowID> = []
    /// Keys from the last full read: the quick look has no labels to make them from.
    private var knownKeys: [CGWindowID: String] = [:]
    private var lastRestoreFailure: Date?
    private var fakeNotch: FakeNotchWindow?

    /// `SPILL_QUIET=1`: the app starts and stays running but adds no icon, opens no window, moves nothing and takes
    /// no clicks or keys. For checking that a build starts without touching the menu bar of whoever is using the Mac.
    static let quiet = ProcessInfo.processInfo.environment["SPILL_QUIET"] == "1"

    func applicationDidFinishLaunching(_ note: Notification) {
        if Self.quiet {
            NSLog("Spill: %@ started quietly", Updater.version)
            Updater.launched()
            // The windows are made but not shown. With the installer's test home nothing of the user's is touched.
            if CommandLine.arguments.contains(Installer.installedFlag) { showFirstLook(usedBefore: true) }
            if ProcessInfo.processInfo.environment["SPILL_UPDATE_FEED"] != nil { Updater.shared.start() }
            return
        }
        // A version downloaded before the Mac was shut down goes in first; Spill then opens again as that version.
        guard Updater.shared.hasLeftover else { setUp(); return }
        Task { @MainActor in if await !Updater.shared.installLeftover() { setUp() } }
    }

    private func setUp() {
        let defaults = UserDefaults.standard
        // Someone who had Spill before the guide existed: it has kept choices, or macOS lets it move items.
        let usedBefore = defaults.bool(forKey: Self.welcomeKey) || AXIsProcessTrusted()
            || ["placements", "anchors", "externalOrder", "NSStatusItem Preferred Position \(autosaveName)"].contains { defaults.object(forKey: $0) != nil }

        // Earlier builds pinned the icon at the far right; now it is put in the last slot before the notch at every launch.
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(autosaveName)")
        UserDefaults.standard.removeObject(forKey: "boundaryPlaced")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = autosaveName
        OwnItems.register(statusItem, as: .icon)
        if let button = statusItem.button {
            button.image = Art.glyph()
            button.image?.accessibilityDescription = "Spill"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let code = (defaults.object(forKey: "hotkeyKeyCode") as? Int).map(UInt32.init) ?? Hotkey.defaultKeyCode
        let mods = (defaults.object(forKey: "hotkeyModifiers") as? Int).map(UInt32.init) ?? Hotkey.defaultModifiers
        hotkey = Hotkey(keyCode: code, modifiers: mods) { [weak self] in self?.toggle() }

        ItemDriver.shared.log = { NSLog("Spill: %@", $0) }
        // The open panel lies over the menu bar around the notch and would catch the drag.
        ItemDriver.shared.onHandDrag = { [weak self] dragging in
            guard let self, self.panel.isOpen else { return }
            self.panel.ignoresMouseEvents = dragging
        }

        // Clicking the notch opens the panel; clicking anywhere else closes it.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            Task { @MainActor in self?.globalClick(event) }
        }) { monitors.append(m) }

        // Command-drag a menu bar item onto Spill's icon to put it in Spill.
        dragWatcher = DragWatcher(
            dropZones: { [weak self] in
                // On an external display Spill stands aside, so there is nothing to drop onto.
                guard let self, ItemDriver.menuBarIsNotched(), let f = self.statusItem.button?.window?.frame else { return [] }
                // The icon with room either side (the neighbours slide aside while an item is dragged), the hint
                // under it, and the panel if it is open.
                var zones = [NSRect(x: f.minX - 70, y: f.minY - 12, width: f.width + 100, height: f.height + 24)]
                if self.hint.isVisible { zones.append(self.hint.frame) }
                if self.panel.isOpen { zones.append(self.panel.frame) }
                return zones
            },
            onHint: { [weak self] on in
                guard let self else { return }
                if on, let frame = self.statusItem.button?.window?.frame {
                    let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
                    self.hint.open(under: frame, notch: screen?.spillNotch)
                } else {
                    self.hint.close(swallowed: false)
                }
            },
            onDrop: { [weak self] id in
                self?.hint.close(swallowed: true)
                self?.dropped(id)
            })

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: CLI.showNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.show() }
        }
        dnc.addObserver(forName: CLI.settingsNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.openSettings() }
        }
        dnc.addObserver(forName: CLI.placeNote, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["windowID"] as? String).flatMap(UInt32.init)
            let placement = (note.userInfo?["placement"] as? String).flatMap(Placement.init(rawValue:))
            let before = (note.userInfo?["before"] as? String).flatMap(UInt32.init)
            Task { @MainActor in
                guard let self, let id, let placement else { return }
                self.library.refresh()
                guard let entry = self.library.entries.first(where: { $0.id == id }) else { return }
                if let before, let next = self.library.entries.first(where: { $0.id == before }) {
                    self.library.store.setAnchor(next.item, for: entry.item)
                }
                self.change(entry, to: placement)
            }
        }
        dnc.addObserver(forName: CLI.clickNote, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["windowID"] as? String).flatMap(UInt32.init)
            let right = (note.userInfo?["button"] as? String) == "right"
            Task { @MainActor in
                guard let self, let id, let item = Enumerator.item(windowID: id) else { return }
                self.pick(item, button: right ? .right : .left)
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            // At launch the icon also moves into the last slot before the notch even when it is in view.
            await self.placeIconIfNeeded()
            await self.reconcile()
        }

        // Things that rearrange the menu bar behind Spill's back: displays coming and going (lid, monitor),
        // waking up, apps starting and quitting. Each one gets a look a moment later, and a slow timer catches the rest.
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleCheck(after: 1.5) }
        }
        let wnc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification, NSWorkspace.screensDidWakeNotification] {
            wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scheduleCheck(after: 2.5) }
            }
        }
        checkTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.healthCheck() }
        }
        if UserDefaults.standard.bool(forKey: "debugFakeNotch"), let screen = NSScreen.screens.first, let notch = screen.spillNotch {
            fakeNotch = FakeNotchWindow(notch: notch)
        }

        if CommandLine.arguments.contains("--show") { show() }
        if CommandLine.arguments.contains("--settings") { openSettings() }

        Updater.launched()
        Updater.shared.start()
        showFirstLook(usedBefore: usedBefore)
    }

    private func showFirstLook(usedBefore: Bool) {
        let news = WhatsNewStore.due(usedBefore: usedBefore)
        let look = FirstLook.decide(guideSeen: UserDefaults.standard.bool(forKey: Self.welcomeKey), usedBefore: usedBefore,
                                    installed: CommandLine.arguments.contains(Installer.installedFlag), hasNews: !news.isEmpty)
        NSLog("Spill: first look: %@", "\(look)")
        switch look {
        case .guide: showWelcome(usedBefore: usedBefore)
        case .whatsNew: showWhatsNew(news)
        case .panel: show()
        case .nothing: break
        }
    }

    // MARK: - The guide and What's New

    private static let welcomeKey = "welcomeDone"
    private var welcomeWindow: PaperWindow?
    private var newsWindow: PaperWindow?

    func showWelcome(fromSettings: Bool = false, usedBefore: Bool = true) {
        if let welcomeWindow { NSApp.activate(); welcomeWindow.makeKeyAndOrderFront(nil); return }
        let model = WelcomeModel(again: usedBefore)
        let window = PaperWindow(WelcomeView(model: model), title: tr("Welcome to Spill"))
        welcomeWindow = window
        model.allowAccessibility = { [weak self] in self?.openAccessibilitySettings() }
        model.allowScreenRecording = { [weak self] in self?.openScreenRecordingSettings() }
        model.finish = { [weak self, weak model] in
            guard let self, let window = self.welcomeWindow else { return }
            self.welcomeWindow = nil
            window.onClose = nil
            window.close()
            UserDefaults.standard.set(true, forKey: Self.welcomeKey)
            // From the sample to the real thing.
            if !fromSettings, model?.flow.page == .settings, AXIsProcessTrusted() { self.show() }
        }
        window.onClose = { [weak model] in model?.end() }
        if Self.quiet { NSLog("Spill: guide window %@", NSStringFromRect(window.frame)); return }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// In front but without taking the keyboard: an update can arrive while someone is typing.
    func showWhatsNew(_ entries: [WhatsNew.Entry]) {
        newsWindow?.close()
        let window = PaperWindow(WhatsNewView(entries: entries) { [weak self] in self?.newsWindow?.close() }, title: tr("What's New"))
        window.onClose = { [weak self] in self?.newsWindow = nil }
        newsWindow = window
        if Self.quiet { NSLog("Spill: What's New window %@", NSStringFromRect(window.frame)); return }
        window.orderFrontRegardless()
    }

    func applicationWillTerminate(_ note: Notification) { Updater.shared.installOnQuit(shuttingDown: shuttingDown) }

    /// Quitting because of a logout, restart or shutdown rather than on its own.
    private var shuttingDown = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        shuttingDown = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
        guard ItemDriver.shared.hasTemporarilyShownItem else { return .terminateNow }
        Task { @MainActor in
            await ItemDriver.shared.rehide()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    // MARK: - Where the icon lives

    private var iconWindowID: CGWindowID? { OwnItems.windowID(.icon) }

    /// The icon goes in the last slot before the notch (macOS does not remember a position set by a synthetic
    /// drag, so this runs at every launch, and again whenever the notch swallows the icon).
    private func placeIconIfNeeded() async {
        guard AXIsProcessTrusted() else { return }
        for _ in 0..<30 where iconWindowID == nil { try? await Task.sleep(for: .milliseconds(100)) }
        guard let id = iconWindowID else { return }
        _ = await ItemDriver.shared.placeIcon(iconWindowID: id)
    }

    private func ensureDivider() {
        if divider == nil {
            divider = Divider()
            ItemDriver.shared.divider = divider
        }
    }

    /// Opens the divider and puts it at the left edge of the visible items. Only then is closing it safe.
    private func prepareDivider() async -> Bool {
        ensureDivider()
        divider?.setOpen(true)
        try? await Task.sleep(for: .milliseconds(150))
        // An icon pushed out of view (an item put back next to the notch shoves it left) is put back first,
        // otherwise the divider cannot be placed.
        if !iconIsVisible() { await placeIconIfNeeded() }
        return await ItemDriver.shared.placeDivider(iconWindowID: iconWindowID, tucked: tuckedWindowIDs())
    }

    /// Items the user chose to tuck (they belong left of the divider), without the ones Spill never moves: waiting
    /// for one of those to be behind the divider would make every placement fail.
    private func tuckedWindowIDs() -> Set<CGWindowID> {
        let stored = library.store.all
        let notched = ItemDriver.menuBarIsNotched()
        return Set(Enumerator.items().filter { !$0.isImmovable && Arrangement.keptOut(stored[$0.key], notched: notched) }.map(\.windowID))
    }

    /// Closes the divider (10 000 points wide) and checks that no item the user wants in the menu bar went
    /// with it. If one did, the divider opens again at once and false is returned.
    /// After a divider placement failed: closes it again when that hides nothing that should stay, so the
    /// items tucked earlier do not all come out because one move went wrong.
    private func abandonDivider() async {
        guard let divider, divider.isOpen else { return }
        if ItemDriver.shared.dividerWouldHideWantedItems(tucked: tuckedWindowIDs()) {
            NSLog("Spill: the divider stays open; closing it would hide items that should stay")
            return
        }
        divider.setOpen(false)
        try? await Task.sleep(for: .milliseconds(300))
        if !iconIsVisible() { await placeIconIfNeeded() }
    }

    private func closeDividerSafely() async -> Bool {
        guard let divider else { return true }
        await ItemDriver.shared.settle()
        if ItemDriver.shared.dividerWouldHideWantedItems(tucked: tuckedWindowIDs()) {
            NSLog("Spill: divider is not at the left edge; leaving it open")
            divider.setOpen(true)
            return false
        }
        let stored = library.store.all
        let before = Enumerator.items().filter { $0.state == .visible && !$0.isImmovable }
        let notched = ItemDriver.menuBarIsNotched()
        let expected = before.filter { !Arrangement.keptOut(stored[$0.key], notched: notched) }.map(\.windowID)
        divider.setOpen(false)
        try? await Task.sleep(for: .milliseconds(600))
        let now = Set(Enumerator.items(withLabels: false).filter { $0.state == .visible }.map(\.windowID))
        if expected.contains(where: { !now.contains($0) }) {
            NSLog("Spill: closing the divider hid items that should stay; opening it again")
            divider.setOpen(true)
            return false
        }
        if !iconIsVisible() { await placeIconIfNeeded() }
        return true
    }

    /// Tucks the given items in view and closes the divider over everything meant to be tucked. When the divider
    /// turns out not to be at the left edge after the moves, it is placed and closed once more right away.
    private func tuck(_ ids: [CGWindowID]) async {
        for _ in 0..<2 {
            guard await prepareDivider() else {
                NSLog("Spill: could not place the divider; items stay where they are")
                lastRestoreFailure = Date()
                await abandonDivider()
                return
            }
            for id in ids {
                // Opening the divider can bring an item into view that is on the right side of it already.
                if let d = divider?.windowID.flatMap(ItemDriver.frame(of:)), let f = ItemDriver.frame(of: id), f.maxX <= d.minX + 1 { continue }
                _ = await ItemDriver.shared.tuck(windowID: id)
                await ItemDriver.shared.settle()
            }
            if await closeDividerSafely() { lastRestoreFailure = nil; return }
        }
        lastRestoreFailure = Date()
    }

    private func currentDivider() -> Reconcile.Divider {
        guard let divider, let id = divider.windowID, let f = ItemDriver.frame(of: id) else { return .missing }
        return divider.isOpen ? .open(f) : .closed(f)
    }

    private func look(_ items: [MenuBarItem]) -> Reconcile.Look {
        Reconcile.Look(items: items, stored: library.store.all, notched: ItemDriver.menuBarIsNotched(),
                       divider: currentDivider(), iconVisible: iconIsVisible(), lastVisible: lastVisibleKeys, released: released,
                       placesKnown: !SharedBar.isUsed, seen: Set(knownKeys.keys))
    }

    // MARK: - Keeping things right

    private func scheduleCheck(after seconds: Double) {
        pendingCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in Task { @MainActor in await self?.healthCheck() } }
        pendingCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Runs on every trigger (displays, wake, apps starting and quitting, the slow timer). A cheap look first
    /// (window list only, a few ms); the full read and `reconcile` only when something moved or is out of place.
    private func healthCheck() async {
        guard AXIsProcessTrusted(), !turns.isTaken, library.moving.isEmpty, !ItemDriver.shared.hasTemporarilyShownItem,
              NSEvent.pressedMouseButtons == 0, !panel.isOpen else { return }
        // Spill's own picture taking turns on macOS's recording indicator for a few seconds, which shoves the
        // items next to the notch about; wait for it to go rather than chase it.
        if let shot = Library.lastCapture, case let past = Date().timeIntervalSince(shot), past < 20 {
            scheduleCheck(after: 20 - past + 0.1)
            return
        }
        let quick = Enumerator.items(withLabels: false)
        let signature = quick.map { "\($0.windowID):\($0.state.rawValue)" }.sorted().joined(separator: ",")
        if ItemDriver.menuBarIsNotched() { released = [] }
        if signature == lastSignature, Reconcile.plan(look(quick)).isEmpty {
            rememberExternalOrder(quick)
            return
        }
        await reconcile()
    }

    /// Reads the menu bar, asks `Reconcile.plan` what it needs and does it. The one place that moves things on
    /// its own, so the result depends on the menu bar and the user's choices, never on which event came first.
    private func reconcile() async {
        guard AXIsProcessTrusted(), turns.takeNow() else { return }
        defer { turns.give() }
        await putRight()
    }

    private func putRight() async {
        let displays = Enumerator.displays()
        // The full read asks every app for its labels (about half a second): off the main thread.
        let items = await Task.detached(priority: .utility) { Enumerator.items(displays: displays) }.value
        // Right after a space or display switch the window list can briefly report nothing on screen; skip that moment.
        guard items.contains(where: { $0.state == .visible }) else { return }
        if ItemDriver.menuBarIsNotched() { released = [] }
        let now = look(items), plan = Reconcile.plan(now)
        if !now.notched {
            let out = items.filter { $0.state != .visible && !$0.isImmovable && !Arrangement.keptOut(now.stored[$0.key], notched: false) }
            if !out.isEmpty {
                NSLog("Spill: out of sight on the external display: %@; divider %@, let out before: %d",
                      out.map { "\($0.displayName) at \(Int($0.frame.minX))" }.joined(separator: ", "), "\(now.divider)", now.released.count)
            }
        }
        // Moving an item posts a drag and puts the pointer back where it was: under a moving hand that is a jump.
        // Wait for the pointer to rest; if it does not, look again in a moment.
        if !plan.isEmpty, !(await pointerIsResting()) {
            NSLog("Spill: the pointer is in use; moving items a little later")
            scheduleCheck(after: 2)
            return
        }
        for step in plan {
            switch step {
            case .placeIcon:
                NSLog("Spill: the icon is out of view; putting it back next to the notch")
                await placeIconIfNeeded()
            case .release:
                NSLog("Spill: on an external display; opening the divider")
                await release(items)
            case .untuck(let id):
                let name = items.first { $0.windowID == id }?.displayName ?? "\(id)"
                NSLog("Spill: %@ is behind the divider but belongs in the menu bar; bringing it back", name)
                _ = await ItemDriver.shared.untuck(windowID: id)
            case .tuck(let ids):
                // A tuck that just failed is not retried for 20 seconds, so a menu bar Spill cannot fix is not shaken every 8.
                if let failed = lastRestoreFailure, Date().timeIntervalSince(failed) < 20 { continue }
                NSLog(ids.isEmpty ? "Spill: items meant to be tucked are not behind a closed divider; closing it"
                                  : "Spill: tucking %d item(s) that are in view", ids.count)
                await tuck(ids)
            }
        }
        let after = await Task.detached(priority: .utility) { Enumerator.items(displays: displays) }.value
        knownKeys = Dictionary(after.map { ($0.windowID, $0.key) }, uniquingKeysWith: { a, _ in a })
        lastVisibleKeys = Set(after.filter { $0.state == .visible }.map(\.key))
        lastSignature = after.map { "\($0.windowID):\($0.state.rawValue)" }.sorted().joined(separator: ",")
        library.refreshInBackground()
    }

    /// Opens the divider for an external display. The items come back in the order they have behind it; only the ones
    /// Spill dragged there out of the middle of the row need moving, back to where they were on that display.
    private func release(_ items: [MenuBarItem]) async {
        released.formUnion(items.map(\.windowID))
        divider?.setOpen(true)
        try? await Task.sleep(for: .milliseconds(200))
        let stored = library.store.all
        let saved = library.store.externalOrder
        // One move at a time, each from a fresh look: a move shifts its neighbours, and one that did not land is
        // seen and done again. The limit keeps an item that will not move from being tried forever.
        for _ in 0..<(2 * stored.count + 2) {
            await ItemDriver.shared.settle()
            let row = Arrangement.ordered(Enumerator.items().filter { $0.state == .visible })
            let movable = Set(row.filter { stored[$0.key] == .spill && !$0.isImmovable }.map(\.key))
            guard let step = Arrangement.restoring(saved, in: row.map(\.key), movable: movable).first,
                  let item = row.first(where: { $0.key == step.key }), let next = row.first(where: { $0.key == step.leftOf }) else { break }
            _ = await ItemDriver.shared.place(item, leftOf: next.windowID)
        }
        // Spill's icon and the open divider (an empty gap) go to the left end, not between the user's items.
        await placeIconIfNeeded()
        _ = await ItemDriver.shared.placeDivider(iconWindowID: iconWindowID, tucked: tuckedWindowIDs())
    }

    /// Notes the order of the menu bar on an external display while nothing is out of place there.
    private func rememberExternalOrder(_ items: [MenuBarItem]) {
        guard !ItemDriver.menuBarIsNotched() else { return }
        let row = Arrangement.ordered(items.filter { $0.state == .visible && !$0.isRecordingIndicator })
        let keys = row.compactMap { knownKeys[$0.windowID] }
        if keys.count == row.count, !keys.isEmpty { library.store.externalOrder = keys }
    }

    /// True once the pointer has stayed put, no button down, for a quarter of a second; false after 3 seconds of motion.
    private func pointerIsResting() async -> Bool {
        for _ in 0..<12 {
            let before = NSEvent.mouseLocation
            try? await Task.sleep(for: .milliseconds(250))
            if NSEvent.mouseLocation == before, NSEvent.pressedMouseButtons == 0 { return true }
        }
        return false
    }

    /// Whether the icon is drawn: not under the notch, not pushed off the screen, not hidden behind the app menus.
    private func iconIsVisible() -> Bool {
        guard let id = iconWindowID, let frame = ItemDriver.frame(of: id) else { return false }
        return Geometry.state(frame: frame, isOnScreen: ItemDriver.isOnScreen(id), displays: Enumerator.displays()) == .visible
    }

    /// The icon's centre x in screen coordinates and its screen, if the icon is in view.
    private func iconAnchor() -> (anchorX: CGFloat?, screen: NSScreen?) {
        guard let window = statusItem.button?.window, window.isVisible, iconIsVisible() else { return (nil, nil) }
        let frame = window.frame
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }) else {
            return (nil, nil)
        }
        if let notch = screen.spillNotch,
           notch.insetBy(dx: -2, dy: 0).intersects(CGRect(x: frame.minX, y: notch.minY, width: frame.width, height: notch.height)) {
            return (nil, screen)
        }
        return (frame.midX, screen)
    }

    // MARK: - Triggers

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        NSLog("Spill: click on the icon")
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    private func globalClick(_ event: NSEvent) {
        let p = NSEvent.mouseLocation, command = event.modifierFlags.contains(.command)
        if ItemDriver.shared.isOwnDrag(command: command) { return }
        if panel.isOpen {
            if !panel.frame.contains(p) { NSLog("Spill: click at %.0f,%.0f is outside the panel %@; closing it", p.x, p.y, NSStringFromRect(panel.frame)); dismiss() }
            return
        }
        guard UserDefaults.standard.object(forKey: "clickNotch") as? Bool ?? true, event.type == .leftMouseDown else { return }
        for screen in NSScreen.screens {
            guard let notch = screen.spillNotch else { continue }
            if Geometry.isClick(at: p, onNotch: notch, command: command) { NSLog("Spill: click on the notch"); show(on: screen); return }
        }
    }

    func toggle() { panel.isOpen ? dismiss() : show() }

    func dismiss() { panel.hide(); stopLive() }

    private func startLive() {
        liveTimer?.invalidate()
        liveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                guard self.panel.isOpen else { self.stopLive(); return }
                self.library.retakeTucked()
            }
        }
    }

    private func stopLive() {
        liveTimer?.invalidate()
        liveTimer = nil
    }

    func show(on preferred: NSScreen? = nil) {
        // Open at once with what was read last time; the fresh read lands a moment later.
        if library.entries.isEmpty { library.refresh() } else { library.refreshInBackground(retakeChanged: true) }
        let anchor = iconAnchor()
        let screen = preferred ?? anchor.screen
            ?? NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let screen else { NSLog("Spill: no screen to open the panel on"); return }
        // A notched display gets the island that grows out of the notch; any other display gets the popover
        // under Spill's icon (an external monitor whose menu bar overflowed).
        let notch = screen.spillNotch
        let anchorX = anchor.screen == screen ? anchor.anchorX : nil
        present(on: screen, anchorX: anchorX, notch: notch, retry: true)
        startLive()
    }

    /// Opens the panel in a new window. After hours of opening and closing, macOS was seen to stop drawing the one
    /// window the panel always reused: AppKit took it as shown, the screen showed nothing, and every click closed
    /// it. A new window each time costs nothing, and if the window still has not reached the screen a moment
    /// later it is replaced once more.
    private func present(on screen: NSScreen, anchorX: CGFloat?, notch: CGRect?, retry: Bool) {
        if !panel.isOpen {
            panel.orderOut(nil)
            panel = PanelWindow()
            panel.onDismiss = { [weak self] in self?.dismiss() }
        }
        let shown = panel
        shown.show(library: library, anchorX: anchorX, notch: notch, on: screen,
                   pick: { [weak self] item, button in self?.pick(item, button: button) },
                   dragOut: { [weak self] item in
                       guard let self else { return }
                       self.dismiss()
                       guard let entry = self.library.entries.first(where: { $0.id == item.windowID }) else { return }
                       self.change(entry, to: .menuBar)
                   },
                   close: { [weak self] in self?.dismiss() },
                   openSettings: { [weak self] in self?.dismiss(); self?.openSettings() },
                   fix: { [weak self] action in self?.fix(action) })
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak shown] in
            guard let self, let shown, shown === self.panel, shown.isOpen, !shown.isOnScreenNow else { return }
            NSLog("Spill: the panel window %d did not reach the screen%@", shown.windowNumber, retry ? "; opening it in a new one" : "")
            guard retry else { return }
            shown.orderOut(nil)
            self.present(on: screen, anchorX: anchorX, notch: notch, retry: false)
        }
    }

    // MARK: - Acting on an item

    private func pick(_ item: MenuBarItem, button: CGMouseButton) {
        dismiss()
        Task { @MainActor in
            // The panel retracts while the item is brought into view; the click goes out only once it has left
            // the screen (on a notched display the island covers the spot where the item appears).
            for _ in 0..<30 where self.panel.isVisible { try? await Task.sleep(for: .milliseconds(20)) }
            let mine = await self.turns.take(within: .seconds(20))
            let outcome = await ItemDriver.shared.activate(windowID: item.windowID, button: button)
            if mine { self.turns.give() }
            NSLog("Spill: %@ -> %@", item.displayName, outcome.rawValue)
            if outcome == .needsAccessibility { self.openAccessibilitySettings() }
        }
    }

    private func fix(_ action: Library.Note.Action) {
        switch action {
        case .accessibility: openAccessibilitySettings()
        case .screenRecording: openScreenRecordingSettings()
        case .none: break
        }
    }

    /// An item was dropped on Spill's icon.
    private func dropped(_ windowID: CGWindowID) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450)) // let macOS finish its own move
            library.refresh()
            guard let entry = library.entries.first(where: { $0.id == windowID }), !entry.item.isImmovable else { return }
            change(entry, to: .spill)
        }
    }

    // MARK: - Settings

    func openSettings() {
        library.refresh()
        if settingsWindow == nil {
            settingsWindow = SettingsWindow(library: library, actions: SettingsActions(
                change: { [weak self] entry, placement in self?.change(entry, to: placement) },
                allowAccessibility: { [weak self] in self?.openAccessibilitySettings() },
                allowScreenRecording: { [weak self] in self?.openScreenRecordingSettings() },
                showWelcome: { [weak self] in self?.showWelcome(fromSettings: true) },
                showWhatsNew: { [weak self] in self?.showWhatsNew(WhatsNewStore.latest) }))
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// The user picked where an item should live.
    private func change(_ entry: Entry, to placement: Placement) {
        var item = entry.item
        guard !library.moving.contains(item.windowID), library.effective(entry) != placement else { return }
        library.moving.insert(item.windowID)
        released = Reconcile.released(released, choosing: item, was: library.store.placement(for: item))
        Task { @MainActor in
            defer {
                library.moving.remove(item.windowID)
                library.refresh()
            }
            guard await turns.take(within: .seconds(60)) else {
                NSLog("Spill: %@ could not be moved, other moves took too long", item.displayName)
                return
            }
            defer { turns.give() }
            // It may have moved while this waited.
            item = Enumerator.items().first { $0.windowID == item.windowID } ?? item
            switch placement {
            case .menuBar:
                let previous = library.store.placement(for: item)
                library.setStored(.menuBar, for: item)
                if !item.state.isReachable {
                    let neighbour = library.store.anchor(for: item).flatMap { key in
                        Enumerator.items().first { $0.key == key && $0.state == .visible }
                    }
                    if await ItemDriver.shared.untuck(windowID: item.windowID, before: neighbour?.windowID) {
                        // Putting it next to the notch can shove Spill's own icon out of view.
                        if !iconIsVisible() { await placeIconIfNeeded() }
                    } else {
                        // It did not move: keep the old choice so the record matches the menu bar.
                        NSLog("Spill: could not bring %@ back", item.displayName)
                        if let previous { library.setStored(previous, for: item) }
                    }
                }
            case .spill, .hidden:
                library.setStored(placement, for: item)
                // Already out of sight: only the list changes, except for a Hidden one set to Spill on an external display.
                guard item.state == .visible else {
                    if !Arrangement.keptOut(placement, notched: ItemDriver.menuBarIsNotched()) {
                        await ItemDriver.shared.rehide()
                        await putRight()
                    }
                    return
                }
                // Set to Spill on an external display: remembered, and tucked once the Mac is back on its own screen.
                guard Arrangement.keptOut(placement, notched: ItemDriver.menuBarIsNotched()) else { return }
                // Remember who was on its right, so that "Menu bar" puts it back there.
                let right = Arrangement.ordered(Enumerator.items()).first { $0.state == .visible && $0.frame.minX > item.frame.minX }
                library.store.setAnchor(right, for: item)
                guard await prepareDivider() else {
                    NSLog("Spill: could not place the divider; %@ stays in the menu bar", item.displayName)
                    library.setStored(.menuBar, for: item)
                    await abandonDivider()
                    return
                }
                let ok = await ItemDriver.shared.tuck(windowID: item.windowID)
                let closed = await closeDividerSafely()
                if !ok || !closed {
                    NSLog("Spill: could not tuck %@", item.displayName)
                    library.setStored(.menuBar, for: item)
                    if !closed { _ = await ItemDriver.shared.untuck(windowID: item.windowID) }
                }
            }
        }
    }

    // MARK: - Menu

    private func showMenu() {
        let menu = NSMenu()
        if case .ready(let version) = Updater.shared.state {
            menu.addItem(withTitle: trRestartTo(version), action: #selector(menuUpdate), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: tr("Show Tucked Items"), action: #selector(menuShow), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Settings…"), action: #selector(menuSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: tr("Quit Spill"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuShow() { show() }
    @objc private func menuUpdate() { Updater.shared.restart() }
    @objc private func menuSettings() { openSettings() }

    @objc func openAccessibilitySettings() {
        // Shows the system prompt and the list; the user flips the switch themselves.
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func openScreenRecordingSettings() {
        CGRequestScreenCaptureAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
}
