import AppKit
import CoreGraphics

/// The invisible status item Spill keeps at the left edge of the visible items. Closed, it is 10 000 points
/// wide and pushes everything left of it out of sight; open, it is a few points wide, so the tucked items
/// come back into view and one can be dropped next to it.
@MainActor
public protocol DividerControl: AnyObject {
    /// The divider's window, once it exists.
    var windowID: CGWindowID? { get }
    /// The rest of the divider where one piece may not be wide enough (macOS 27), in order from the first one leftwards.
    var moreWindowIDs: [CGWindowID] { get }
    var isOpen: Bool { get }
    func setOpen(_ open: Bool)
}

/// Opens a status item's menu as if the user clicked it in the menu bar.
///
/// A visible item gets a synthetic click on its own window. An item behind the notch or off-screen is
/// first moved into the visible stretch with a synthetic Command-drag (the same mechanism a user's
/// ⌘-drag uses, and the one Ice, Thaw and Bartender rely on), clicked there so its menu opens in the
/// normal place, and moved back once its menu or popover has closed.
///
/// All synthetic events carry the target window's ID, so they reach the item wherever the pointer is;
/// the pointer is put back where it was right after (it is never hidden: a hidden pointer can stay hidden).
/// Requires Accessibility.
@MainActor
public final class ItemDriver {
    public static let shared = ItemDriver()

    public enum Outcome: String, Codable, Sendable {
        case clicked            // was visible, clicked in place
        case shownAndClicked    // moved into view, clicked, will be moved back
        case pressedInPlace     // no room to bring it into view; AXPress where it is
        case needsAccessibility
        case notFound
        case failed
    }

    public var log: (String) -> Void = { print("[spill]", $0) }
    public weak var divider: DividerControl?

    /// Where a temporarily shown item goes when its menu has closed.
    private enum Back {
        case position(Geometry.ReturnDestination)
        case tuck
    }

    private struct TempShown {
        var windowID: CGWindowID
        var pid: pid_t
        var returnTo: Back
        var shownAt = Date()
        var baseline: Set<CGWindowID>
        var sawInterface = false
        var closedSince: Date?
    }

    private var tempShown: TempShown?
    private var watchTimer: Timer?
    private var liveTaps: [EventTap] = []
    /// One move at a time.
    private let turns = Turns()
    private let patience: Duration = .seconds(15)

    /// When Spill last sent a mouse event of its own. Global event monitors see these too, so Spill's own
    /// drag watcher uses this to tell them from the user's.
    public private(set) var lastSyntheticEvent = Date.distantPast

    /// macOS 27: true while an item is dragged with the real pointer. Nothing of Spill's may be in its way then.
    public var onHandDrag: ((Bool) -> Void)?

    /// Whether a mouse event a monitor just saw is one of Spill's own drags.
    public func isOwnDrag(command: Bool, now: Date = Date()) -> Bool {
        command && now.timeIntervalSince(lastSyntheticEvent) < 0.4
    }

    // MARK: - Public

    public func activate(windowID: CGWindowID, button: CGMouseButton = .left) async -> Outcome {
        guard AXIsProcessTrusted() else { return .needsAccessibility }
        guard await turns.take(within: patience) else { return .failed }
        defer { turns.give() }

        if let t = tempShown, t.windowID != windowID { await rehide() }

        let items = Enumerator.items()
        guard let item = items.first(where: { $0.windowID == windowID }) else { return .notFound }

        if item.state == .visible {
            await click(item, button: button)
            return .clicked
        }

        if SharedBar.isUsed {
            // Nothing has to move: the item opens its menu from behind the «.
            lastSyntheticEvent = Date()
            return button == .right && AXExtras.showMenu(item) || AXExtras.press(item) ? .pressedInPlace : .failed
        }

        let back: Back
        // Meant to be out of the menu bar (tucked or hidden): back behind the divider, wherever it happens to be now
        // (an item can also sit undrawn just right of the notch).
        if isTucked(item) || Arrangement.keptOut(PlacementStore().placement(for: item), notched: Self.menuBarIsNotched()) {
            back = .tuck
        } else if let dest = Geometry.returnDestination(for: item, in: items) {
            back = .position(dest)
        } else {
            log("no way back for \(item.displayName); pressing in place")
            return AXExtras.press(item) ? .pressedInPlace : .failed
        }
        guard let shown = await bringIntoView(item, items: items) else {
            log("no room to show \(item.displayName); pressing in place")
            return AXExtras.press(item) ? .pressedInPlace : .failed
        }

        tempShown = TempShown(windowID: item.windowID, pid: item.pid, returnTo: back,
                              // The item's own app is left out: its menu can already be open by now (the move
                              // itself can open it), and that menu must count as the item's interface.
                              baseline: Set(Self.onScreenWindows().filter { !($0.pid == item.pid && Self.isMenuOrPopover($0)) }.map(\.windowID)))
        await click(shown, button: button)
        startWatching()
        return .shownAndClicked
    }

    /// Moves a hidden item into the free stretch of the menu bar and waits for it to land.
    /// Returns the item as it is now, or nil when there is no room or the move did not take.
    private func bringIntoView(_ item: MenuBarItem, items: [MenuBarItem], preferring: CGWindowID? = nil) async -> MenuBarItem? {
        let displays = Enumerator.displays()
        guard let display = menuBarDisplay(items: items, displays: displays) else { return nil }
        let limit = Geometry.leftLimit(on: display, appMenuMaxX: Enumerator.appMenuMaxX())
        var chosen: MenuBarItem?
        if let preferring, let p = items.first(where: { $0.windowID == preferring }), p.state == .visible,
           p.frame.minX - item.frame.width >= limit { chosen = p }
        guard let target = chosen ?? Geometry.insertionTarget(forWidth: item.frame.width, items: items, on: display,
                                                              limit: limit, excluding: item.windowID) else { return nil }
        log("showing \(item.displayName) left of \(target.displayName)")
        guard await move(item, to: .leftOf(target.windowID)) else {
            log("move failed")
            return nil
        }
        var shown = item
        for _ in 0..<30 {
            if let now = Enumerator.item(windowID: item.windowID) {
                shown = now
                if now.state == .visible { break }
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return shown
    }

    /// Left of the collapsed divider: out of sight on purpose.
    private func isTucked(_ item: MenuBarItem) -> Bool {
        guard let divider, !divider.isOpen, let id = divider.windowID, let f = Self.frame(of: id) else { return false }
        return item.frame.maxX <= f.minX + 1
    }

    // MARK: - Tucking

    /// Moves an item out of the menu bar, left of the divider. The divider is opened for a moment so
    /// there is somewhere on screen to drop it.
    public func tuck(windowID: CGWindowID) async -> Bool {
        guard AXIsProcessTrusted(), await turns.take(within: patience) else { return false }
        defer { turns.give() }
        if let t = tempShown, t.windowID != windowID { await rehide() }
        return await tuckNow(windowID)
    }

    private func tuckNow(_ windowID: CGWindowID) async -> Bool {
        guard let divider, let did = divider.windowID else { return false }
        let wasOpen = divider.isOpen
        divider.setOpen(true)
        defer { divider.setOpen(wasOpen) }
        guard await waitUntil({ Self.frame(of: did).map { $0.width < 200 && $0.maxX > 0 } ?? false }) else {
            log("divider did not open")
            return false
        }
        guard let item = Enumerator.item(windowID: windowID) else { return false }
        log("tucking \(item.displayName)")
        return await move(item, to: .leftOf(leftEnd(of: divider) ?? did))
    }

    /// The leftmost piece of the divider that is in its place next to the others.
    private func leftEnd(of divider: DividerControl) -> CGWindowID? {
        guard var last = divider.windowID else { return nil }
        for id in divider.moreWindowIDs {
            guard let f = Self.frame(of: id), let right = Self.frame(of: last), abs(f.maxX - right.minX) < 2 else { break }
            last = id
        }
        return last
    }

    /// Lines the other pieces of the divider up left of the first one, so that nothing sits between them.
    private func gatherPieces(of divider: DividerControl) async {
        guard var last = divider.windowID else { return }
        for id in divider.moreWindowIDs {
            guard let f = Self.frame(of: id) else { return }
            let piece = MenuBarItem(windowID: id, pid: ProcessInfo.processInfo.processIdentifier, app: "Spill's divider",
                                    frame: f, isOnScreen: true, state: .visible)
            guard await move(piece, to: .leftOf(last)) else { return }
            last = id
        }
    }

    /// Brings a tucked item back into the menu bar for good (it takes the place of whatever macOS has room for).
    /// `before` is the item it used to sit left of; it goes back there when that item is in view and there is room.
    public func untuck(windowID: CGWindowID, before: CGWindowID? = nil) async -> Bool {
        guard AXIsProcessTrusted(), await turns.take(within: patience) else { return false }
        defer { turns.give() }
        if let t = tempShown, t.windowID == windowID { tempShown = nil; watchTimer?.invalidate(); watchTimer = nil }
        await settle()
        let items = Enumerator.items()
        guard let item = items.first(where: { $0.windowID == windowID }) else { return false }
        if item.state == .visible { return true }
        if SharedBar.isUsed { return await untuckByHand(item, before: before) }
        if await bringIntoView(item, items: items, preferring: before) != nil { return true }
        // An app that has been idle sometimes ignores a whole round of drags; one more after a pause.
        try? await Task.sleep(for: .milliseconds(400))
        let again = Enumerator.items()
        guard let now = again.first(where: { $0.windowID == windowID }) else { return false }
        if now.state == .visible { return true }
        return await bringIntoView(now, items: again, preferring: before) != nil
    }

    /// macOS 27: the divider opens so that the item is in view, and it is dragged over to the divider's right.
    private func untuckByHand(_ item: MenuBarItem, before: CGWindowID?) async -> Bool {
        guard let divider, let did = divider.windowID else { return false }
        let wasOpen = divider.isOpen
        divider.setOpen(true)
        defer { divider.setOpen(wasOpen) }
        guard await waitUntil({ Self.isOnScreen(item.windowID) }, timeout: .seconds(2)) else {
            log("no room to show \(item.displayName)")
            return false
        }
        await settle()
        if let before, Self.isOnScreen(before) { return await move(item, to: .leftOf(before)) }
        return await move(item, to: .rightOf(did))
    }

    /// Waits until the window list holds still. While the menu bar rearranges, macOS reports most items as not drawn for
    /// a moment; picking a place then put items next to Control Center, the only one left in view.
    public func settle(timeout: Duration = .seconds(2)) async {
        func row() -> [String] {
            Enumerator.items(withLabels: false).map { "\($0.windowID):\(Int($0.frame.minX)):\($0.state.rawValue)" }.sorted()
        }
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        var last = row(), still = 0
        while clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(80))
            let now = row()
            still = now == last ? still + 1 : 0
            if still == 3 { return }
            last = now
        }
    }

    /// Moves an item that is in view to just left of another one.
    public func place(_ item: MenuBarItem, leftOf target: CGWindowID) async -> Bool {
        guard AXIsProcessTrusted(), await turns.take(within: patience) else { return false }
        defer { turns.give() }
        log("putting \(item.displayName) back in its place")
        return await move(item, to: .leftOf(target))
    }

    /// Puts Spill's icon in the last slot before the notch: left of the first visible item that leaves room for it.
    /// Returns false when it could not be placed.
    public func placeIcon(iconWindowID: CGWindowID) async -> Bool {
        guard AXIsProcessTrusted(), await turns.take(within: patience) else { return false }
        defer { turns.give() }
        await settle()
        guard let iconFrame = Self.frame(of: iconWindowID) else { return false }
        let items = Enumerator.items()
        let displays = Enumerator.displays()
        guard let display = menuBarDisplay(items: items, displays: displays) else { return false }
        let visible = items.filter { $0.state == .visible && !$0.isImmovable }
            .filter { Geometry.display(for: $0.frame, in: [display]) != nil }
        let shown = Geometry.state(frame: iconFrame, isOnScreen: Self.isOnScreen(iconWindowID), displays: displays) == .visible
        if shown, visible.allSatisfy({ iconFrame.maxX <= $0.frame.minX + 1 }) { return true }
        let limit = Geometry.leftLimit(on: display, appMenuMaxX: Enumerator.appMenuMaxX())
        guard let target = Geometry.insertionTarget(forWidth: iconFrame.width, items: items, on: display, limit: limit) else {
            log("no room for the Spill icon next to the notch")
            return false
        }
        let icon = MenuBarItem(windowID: iconWindowID, pid: ProcessInfo.processInfo.processIdentifier, app: "Spill",
                               frame: iconFrame, isOnScreen: true, state: .visible)
        log("placing the Spill icon left of \(target.displayName)")
        return await move(icon, to: .leftOf(target.windowID))
    }

    /// True when the divider is left of every visible item that must stay visible (all but `tucked`, which
    /// are meant to be left of it) and of Spill's icon, so that closing it pushes out only what is meant to go.
    public func dividerIsSafe(iconWindowID: CGWindowID?, tucked: Set<CGWindowID> = []) -> Bool {
        guard let did = divider?.windowID, let f = Self.frame(of: did) else { log("divider: no window"); return false }
        let displays = Enumerator.displays()
        let visible = Enumerator.items(withLabels: false).filter { $0.state == .visible && !tucked.contains($0.windowID) }
        if let blocker = visible.first(where: { f.maxX > $0.frame.minX + 1 }) {
            log("divider (\(Int(f.minX))-\(Int(f.maxX))) is right of \(blocker.displayName) at \(Int(blocker.frame.minX))")
            return false
        }
        if let loose = Self.tuckedRightOf(f, tucked: tucked) {
            log("divider (\(Int(f.minX))-\(Int(f.maxX))) is left of \(loose.displayName), which is meant to be tucked")
            return false
        }
        if let iconWindowID, let i = Self.frame(of: iconWindowID) {
            if f.maxX > i.minX + 1 { log("divider is right of the icon"); return false }
            if Geometry.state(frame: i, isOnScreen: Self.isOnScreen(iconWindowID), displays: displays) != .visible { log("icon is not visible"); return false }
        }
        return true
    }

    /// Whether closing the divider now would take an item that should stay in view with it. Unlike
    /// `dividerIsSafe` it ignores Spill's own icon: an icon out of view is put back, not a reason to keep
    /// every tucked item on show.
    public func dividerWouldHideWantedItems(tucked: Set<CGWindowID> = []) -> Bool {
        guard let did = divider?.windowID, let f = Self.frame(of: did) else { return true }
        let row = Enumerator.items(withLabels: false).filter { $0.state == .visible }
        guard let wanted = row.first(where: { !tucked.contains($0.windowID) && f.maxX > $0.frame.minX + 1 }) else { return false }
        log("closing the divider (\(Int(f.minX))-\(Int(f.maxX))) would hide \(wanted.displayName) at \(Int(wanted.frame.minX)); \(tucked.count) meant to be tucked")
        return true
    }

    /// An item meant to be tucked that is out of sight (under the notch or the app menus) but right of the
    /// divider, so closing the divider would not take it. Items in view are tucked one by one instead.
    static func tuckedRightOf(_ divider: CGRect, tucked: Set<CGWindowID>) -> MenuBarItem? {
        Enumerator.items(withLabels: false).first {
            $0.state != .visible && tucked.contains($0.windowID) && $0.frame.minX > 0 && $0.frame.minX >= divider.maxX - 1
        }
    }

    /// Moves the divider to the left edge of the visible items (it must be open). Returns whether it is now safe to close.
    public func placeDivider(iconWindowID: CGWindowID?, tucked: Set<CGWindowID> = []) async -> Bool {
        guard AXIsProcessTrusted(), await turns.take(within: patience) else { return false }
        defer { turns.give() }
        guard let divider, divider.isOpen else { return false }
        // A new item's window belongs to Control Center on macOS 26 and shows up a moment after the item does.
        guard await waitUntil({ divider.windowID.flatMap(Self.frame(of:)) != nil }, timeout: .seconds(3)),
              let did = divider.windowID, let f = Self.frame(of: did) else {
            log("the divider has no window")
            return false
        }
        // The window list can still show an item where it was a moment ago, and the divider then lands in the
        // wrong slot: look again and correct it rather than leave it in the middle of the row.
        for _ in 0..<3 {
            await settle()
            if await placeDividerOnce(did, frame: Self.frame(of: did) ?? f, iconWindowID: iconWindowID, tucked: tucked) {
                await gatherPieces(of: divider)
                return true
            }
        }
        return false
    }

    private func placeDividerOnce(_ did: CGWindowID, frame f: CGRect, iconWindowID: CGWindowID?, tucked: Set<CGWindowID>) async -> Bool {
        if dividerIsSafe(iconWindowID: iconWindowID, tucked: tucked) { return true }
        let visible = Enumerator.items(withLabels: false).filter { $0.state == .visible && !tucked.contains($0.windowID) }
        var anchors: [(id: CGWindowID, minX: CGFloat)] = visible.map { ($0.windowID, $0.frame.minX) }
        if let iconWindowID, let i = Self.frame(of: iconWindowID) { anchors.append((iconWindowID, i.minX)) }
        guard let leftmost = anchors.min(by: { $0.minX < $1.minX }) else { return false }
        let iconF = iconWindowID.flatMap { Self.frame(of: $0) }
        log("divider \(Int(f.minX))-\(Int(f.maxX)), icon \(iconF.map { "\(Int($0.minX))-\(Int($0.maxX))" } ?? "?"), leftmost \(leftmost.id) at \(Int(leftmost.minX))")
        // The icon must end up right of the divider. In view, it stays and the divider goes left of it (below); out of
        // view, under the notch or the app menus, the icon is moved over the divider.
        if let iconWindowID, let iconF, f.maxX > iconF.minX + 1,
           Geometry.state(frame: iconF, isOnScreen: Self.isOnScreen(iconWindowID), displays: Enumerator.displays()) != .visible {
            let icon = MenuBarItem(windowID: iconWindowID, pid: ProcessInfo.processInfo.processIdentifier, app: "Spill",
                                   frame: iconF, isOnScreen: true, state: .visible)
            log("moving the icon right of the divider")
            _ = await move(icon, to: .rightOf(did))
            try? await Task.sleep(for: .milliseconds(200))
        }
        if !dividerIsSafe(iconWindowID: iconWindowID, tucked: tucked), let leftmostNow = leftmostAnchor(iconWindowID: iconWindowID, tucked: tucked),
           let now = Self.frame(of: did) {
            let me2 = MenuBarItem(windowID: did, pid: ProcessInfo.processInfo.processIdentifier, app: "Spill", frame: now,
                                  isOnScreen: now.maxX > 0, state: .visible)
            log("placing the divider left of \(leftmostNow)")
            _ = await move(me2, to: .leftOf(leftmostNow))
        }
        // The window list catches up with a move a little later, and while it does most items look undrawn, which
        // would pass for safe: judge only once it holds still.
        await settle()
        return dividerIsSafe(iconWindowID: iconWindowID, tucked: tucked)
    }

    private func leftmostAnchor(iconWindowID: CGWindowID?, tucked: Set<CGWindowID>) -> CGWindowID? {
        var anchors: [(id: CGWindowID, minX: CGFloat)] = Enumerator.items(withLabels: false)
            .filter { $0.state == .visible && !tucked.contains($0.windowID) }.map { ($0.windowID, $0.frame.minX) }
        if let iconWindowID, let i = Self.frame(of: iconWindowID) { anchors.append((iconWindowID, i.minX)) }
        return anchors.min(by: { $0.minX < $1.minX })?.id
    }

    private func waitUntil(_ condition: () -> Bool, timeout: Duration = .milliseconds(800)) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    /// Puts a temporarily shown item back where it was.
    public func rehide() async {
        watchTimer?.invalidate()
        watchTimer = nil
        guard let t = tempShown else { return }
        tempShown = nil
        guard let item = Enumerator.item(windowID: t.windowID) else { return }
        log("putting \(item.displayName) back")
        switch t.returnTo {
        case .position(let destination): _ = await move(item, to: destination)
        case .tuck: _ = await tuckNow(t.windowID)
        }
    }

    public var hasTemporarilyShownItem: Bool { tempShown != nil }

    // MARK: - Rehide watch

    private func startWatching() {
        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkInterface() }
        }
    }

    private func checkInterface() async {
        guard var t = tempShown, !turns.isTaken else { return }
        if NSEvent.pressedMouseButtons != 0 { return }
        // Only a menu or a popover hanging from the menu bar keeps the item in view. A regular app window
        // (an app that opens its main window on click) does not: the item goes back as soon as it is clicked.
        let open = Self.onScreenWindows().contains { w in
            guard !t.baseline.contains(w.windowID) else { return false }
            if Self.isMenuOrPopover(w) { return true }
            if w.layer == Geometry.statusLayer { return false }
            return w.pid == t.pid && w.frame.minY <= 60 && w.frame.width <= 700 && w.frame.height <= 900
        }
        let now = Date()
        if open {
            t.sawInterface = true
            t.closedSince = nil
        } else if t.sawInterface {
            t.closedSince = t.closedSince ?? now
        }
        tempShown = t
        let closedLongEnough = t.closedSince.map { now.timeIntervalSince($0) > 0.5 } ?? false
        let neverOpened = !t.sawInterface && now.timeIntervalSince(t.shownAt) > 2
        let tooLong = now.timeIntervalSince(t.shownAt) > 600
        if closedLongEnough || neverOpened || tooLong {
            guard turns.takeNow() else { return }
            defer { turns.give() }
            await rehide()
        }
    }

    // MARK: - Geometry helpers

    private func menuBarDisplay(items: [MenuBarItem], displays: [DisplayGeometry]) -> DisplayGeometry? {
        Geometry.menuBarDisplay(items: items, displays: displays)
    }

    /// Whether the menu bar with the status items is on a display with a notch (the built-in screen of a
    /// notched MacBook) rather than an external one.
    public static func menuBarIsNotched() -> Bool {
        Geometry.menuBarDisplay(items: Enumerator.items(withLabels: false), displays: Enumerator.displays())?.notch != nil
    }

    /// Whether a status window is really drawn (not hidden behind the app menus or pushed off screen).
    public static func isOnScreen(_ windowID: CGWindowID) -> Bool {
        if SharedBar.isUsed {
            if let kind = OwnItems.kind(of: windowID) { return OwnItems.frame(kind).map(SharedBar.isShown(own:)) ?? false }
            return SharedBar.item(windowID)?.isShown ?? false
        }
        return Enumerator.windows().first { $0.windowID == windowID }?.isOnScreen ?? false
    }

    public static func frame(of windowID: CGWindowID) -> CGRect? {
        if SharedBar.isUsed {
            if let kind = OwnItems.kind(of: windowID) { return OwnItems.frame(kind) }
            return SharedBar.item(windowID)?.frame
        }
        if let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]],
           let entry = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(windowID) }),
           let dict = entry[kCGWindowBounds as String] as? NSDictionary,
           let rect = CGRect(dictionaryRepresentation: dict) {
            return rect
        }
        // Windows that are off-screen (tucked items) are only in the full list.
        return Enumerator.windows().first { $0.windowID == windowID }?.frame
    }

    /// A menu, or a popover of a menu bar app (those sit at the status window level, like the items, but are
    /// taller than the bar).
    static func isMenuOrPopover(_ w: WindowRecord) -> Bool {
        if w.layer == Int(CGWindowLevelForKey(.popUpMenuWindow)) { return true }
        return w.layer == Geometry.statusLayer && w.frame.height > 60
    }

    static func onScreenWindows() -> [WindowRecord] {
        Enumerator.windows().filter(\.isOnScreen)
    }

    // MARK: - Moving

    /// Command-drags `item` next to another item. Returns true once its frame changed (or it was already there).
    func move(_ item: MenuBarItem, to destination: Geometry.ReturnDestination) async -> Bool {
        let targetID: CGWindowID
        switch destination {
        case .leftOf(let id), .rightOf(let id): targetID = id
        }
        guard let start = Self.frame(of: item.windowID), let targetFrame = Self.frame(of: targetID) else {
            log("move: no frame for \(item.windowID) or \(targetID)")
            return false
        }
        switch destination {
        case .leftOf: if abs(start.maxX - targetFrame.minX) < 0.5 { return true }
        case .rightOf: if abs(start.minX - targetFrame.maxX) < 0.5 { return true }
        }
        let end: CGPoint = switch destination {
        case .leftOf: CGPoint(x: targetFrame.minX, y: targetFrame.midY)
        case .rightOf: CGPoint(x: targetFrame.maxX, y: targetFrame.midY)
        }
        if SharedBar.isUsed { return await dragByHand(item, to: destination) }
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        Self.permitAllEvents()

        let cursor = CGEvent(source: nil)?.location
        defer {
            if let cursor { CGWarpMouseCursorPosition(cursor) }
        }

        // On macOS 26 the window belongs to Control Center and the item to its app; the attempts alternate between them.
        let owners = Self.eventOwners(of: item)
        for attempt in 1...4 {
            let pid = owners[(attempt - 1) % owners.count]
            guard
                let down = Self.event(.leftMouseDown, at: CGPoint(x: 20_000, y: 20_000), windowID: item.windowID,
                                      pid: pid, flags: .maskCommand, clickState: 0, source: source),
                let up = Self.event(.leftMouseUp, at: end, windowID: targetID, pid: pid, flags: [],
                                    clickState: 0, source: source)
            else { log("move: could not build events"); return false }
            await scramble(down, pid: pid)
            await waitForFrameChange(item.windowID, from: start)
            await scramble(up, pid: pid)
            await waitForFrameChange(item.windowID, from: start)
            if let now = Self.frame(of: item.windowID), now != start { return true }
            log("move attempt \(attempt) of \(item.displayName) did not take; retrying")
            await wakeUp(item, source: source)
        }
        return false
    }

    /// macOS 27: there is no window to address, so the item is Command-dragged the way a hand does it, with the real
    /// pointer, which goes back where it was. Only an item in view can be picked up.
    private func dragByHand(_ item: MenuBarItem, to destination: Geometry.ReturnDestination) async -> Bool {
        let targetID: CGWindowID = switch destination { case .leftOf(let id), .rightOf(let id): id }
        func inPlace() -> Bool {
            guard let me = Self.frame(of: item.windowID), let it = Self.frame(of: targetID) else { return false }
            return switch destination {
            case .leftOf: abs(me.maxX - it.minX) < 2
            case .rightOf: abs(me.minX - it.maxX) < 2
            }
        }
        if inPlace() { return true }
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        Self.permitAllEvents()
        let cursor = CGEvent(source: nil)?.location
        onHandDrag?(true)
        defer {
            if let cursor { CGWarpMouseCursorPosition(cursor) }
            onHandDrag?(false)
        }
        for attempt in 1...3 {
            guard let from = Self.frame(of: item.windowID), let target = Self.frame(of: targetID), Self.isOnScreen(item.windowID) else {
                log("\(item.displayName) is out of view and cannot be picked up")
                return false
            }
            let start = CGPoint(x: from.midX, y: from.midY)
            let end = CGPoint(x: { if case .leftOf = destination { target.minX - 3 } else { target.maxX + 3 } }(), y: from.midY)
            func send(_ type: CGEventType, _ point: CGPoint) async {
                let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
                event?.flags = .maskCommand
                lastSyntheticEvent = Date()
                event?.post(tap: .cghidEventTap)
                try? await Task.sleep(for: .milliseconds(15))
            }
            await send(.mouseMoved, start)
            await send(.leftMouseDown, start)
            for step in 1...8 { await send(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * CGFloat(step) / 8, y: start.y)) }
            try? await Task.sleep(for: .milliseconds(80))
            await send(.leftMouseUp, end)
            if await waitUntil({ inPlace() }, timeout: .milliseconds(1200)) { return true }
            log("drag attempt \(attempt) of \(item.displayName) did not take")
        }
        return false
    }

    /// The processes a synthetic event for this item can be addressed to.
    private static func eventOwners(of item: MenuBarItem) -> [pid_t] {
        guard #available(macOS 26, *), let host = Enumerator.windows().first(where: { $0.windowID == item.windowID })?.pid,
              host != item.pid else { return [item.pid] }
        return [host, item.pid]
    }

    private func waitForFrameChange(_ windowID: CGWindowID, from start: CGRect, timeout: Duration = .milliseconds(120)) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if let f = Self.frame(of: windowID), f != start { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// An app that has been idle sometimes ignores the first drag; a press and release in place wakes it.
    /// Command is held so the press does not open the item's menu (an open menu swallows the next drag).
    private func wakeUp(_ item: MenuBarItem, source: CGEventSource) async {
        guard let f = Self.frame(of: item.windowID) else { return }
        let p = CGPoint(x: f.midX, y: f.midY)
        if let d = Self.event(.leftMouseDown, at: p, windowID: item.windowID, pid: item.pid, flags: .maskCommand, clickState: 0, source: source),
           let u = Self.event(.leftMouseUp, at: p, windowID: item.windowID, pid: item.pid, flags: .maskCommand, clickState: 0, source: source) {
            await scramble(d, pid: item.pid)
            await scramble(u, pid: item.pid)
        }
    }

    // MARK: - Clicking

    func click(_ item: MenuBarItem, button: CGMouseButton) async {
        guard let source = CGEventSource(stateID: .hidSystemState), let f = Self.frame(of: item.windowID) else { return }
        if SharedBar.isUsed {
            _ = button == .right && AXExtras.showMenu(item) || AXExtras.press(item)
            return
        }
        Self.permitAllEvents()
        let p = CGPoint(x: f.midX, y: f.midY)
        let (downType, upType): (CGEventType, CGEventType) = switch button {
        case .left: (.leftMouseDown, .leftMouseUp)
        case .right: (.rightMouseDown, .rightMouseUp)
        default: (.otherMouseDown, .otherMouseUp)
        }
        guard
            let down = Self.event(downType, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 1, source: source, button: button),
            let up = Self.event(upType, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 1, source: source, button: button)
        else { return }

        let cursor = CGEvent(source: nil)?.location
        await postAndWait(down)
        await postAndWait(up)
        if let cursor { CGWarpMouseCursorPosition(cursor) }
    }

    // MARK: - Events

    private static let windowIDField = CGEventField(rawValue: 0x33)!

    static func event(_ type: CGEventType, at location: CGPoint, windowID: CGWindowID, pid: pid_t, flags: CGEventFlags,
                      clickState: Int64, source: CGEventSource, button: CGMouseButton = .left) -> CGEvent? {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: button) else { return nil }
        e.flags = flags
        e.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(pid))
        e.setIntegerValueField(.eventSourceUserData, value: Int64.random(in: 1...Int64.max))
        e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(windowID))
        e.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(windowID))
        e.setIntegerValueField(windowIDField, value: Int64(windowID))
        if clickState > 0 { e.setIntegerValueField(.mouseEventClickState, value: clickState) }
        return e
    }

    static func same(_ a: CGEvent, _ b: CGEvent) -> Bool {
        a.getIntegerValueField(.eventSourceUserData) == b.getIntegerValueField(.eventSourceUserData) &&
            a.getIntegerValueField(windowIDField) == b.getIntegerValueField(windowIDField)
    }

    static func permitAllEvents() {
        guard let src = CGEventSource(stateID: .combinedSessionState) else { return }
        let all: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents]
        src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateRemoteMouseDrag)
        src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateSuppressionInterval)
        src.localEventsSuppressionInterval = 0
    }

    /// Posts to the session tap and waits (briefly) until the event has gone through it.
    private func postAndWait(_ event: CGEvent, timeout: TimeInterval = 0.2) async {
        lastSyntheticEvent = Date()
        defer { lastSyntheticEvent = Date() }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            var tap: EventTap?
            let finish = { [weak self] in
                guard !finished else { return }
                finished = true
                tap?.invalidate()
                self?.liveTaps.removeAll { $0 === tap }
                tap = nil // break the tap -> handler -> finish -> tap cycle
                cont.resume()
            }
            tap = EventTap(options: .listenOnly, location: .session, types: [event.type]) { _, _, e in
                if Self.same(e, event) { DispatchQueue.main.async { finish() } }
                return Unmanaged.passUnretained(e)
            }
            if let tap { liveTaps.append(tap); tap.enable() }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish() }
            event.post(tap: .cgSessionEventTap)
        }
    }

    /// Ice's delivery trick for drags: a marker event sent to the owning process releases the real
    /// event into the session tap; once the session has seen it, it is also delivered to the process.
    /// Status item drags are only honoured when they arrive both ways.
    private func scramble(_ event: CGEvent, pid: pid_t, timeout: TimeInterval = 0.2) async {
        lastSyntheticEvent = Date()
        defer { lastSyntheticEvent = Date() }
        guard let marker = CGEvent(source: nil) else { return }
        let markerID = Int64.random(in: 1...Int64.max)
        marker.setIntegerValueField(.eventSourceUserData, value: markerID)

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            var tap1: EventTap?
            var tap2: EventTap?
            let finish = { [weak self] in
                guard !finished else { return }
                finished = true
                tap1?.invalidate()
                tap2?.invalidate()
                self?.liveTaps.removeAll { $0 === tap1 || $0 === tap2 }
                tap1 = nil
                tap2 = nil
                cont.resume()
            }
            tap1 = EventTap(options: .defaultTap, location: .pid(pid), types: [marker.type]) { tap, _, e in
                guard e.getIntegerValueField(.eventSourceUserData) == markerID else { return Unmanaged.passUnretained(e) }
                tap.disable()
                event.post(tap: .cgSessionEventTap)
                return nil
            }
            tap2 = EventTap(options: .listenOnly, location: .session, types: [event.type]) { tap, _, e in
                guard Self.same(e, event) else { return Unmanaged.passUnretained(e) }
                tap.disable()
                event.postToPid(pid)
                DispatchQueue.main.async { finish() }
                return Unmanaged.passUnretained(e)
            }
            guard let t1 = tap1, let t2 = tap2 else {
                // Taps unavailable (no Accessibility): fall back to a plain post.
                event.post(tap: .cgSessionEventTap)
                finished = true
                cont.resume()
                return
            }
            liveTaps.append(contentsOf: [t1, t2])
            t1.enable()
            t2.enable()
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish() }
            marker.postToPid(pid)
        }
    }
}
