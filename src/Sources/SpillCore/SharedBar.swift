import AppKit
import ApplicationServices
import CoreGraphics

/// The menu bar of macOS 27, where the whole bar is one window of MenuBarAgent and an item has no window of its own.
///
/// What is left to go by is accessibility: MenuBarAgent's window has one "slot" per item it knows, and each app still
/// lists its own items. When the items do not fit, macOS puts a « at the left edge and keeps the items left of it out of
/// sight; their slots stay in the list, at the places they would have. That is also how Spill tucks items here: its
/// divider grows until everything on its left is behind the «. macOS ignores an item wider than half the display.
public enum SharedBar {
    public static let isUsed: Bool = {
        if #available(macOS 27, *) { return true }
        return false
    }()

    static let agentID = "com.apple.MenuBarAgent"
    private static let itemsPerApp: UInt32 = 64

    /// One place in the bar. The « itself has no element in it.
    public struct Slot: Equatable, Sendable {
        public var frame: CGRect
        public var pid: pid_t?

        public init(frame: CGRect, pid: pid_t?) {
            self.frame = frame
            self.pid = pid
        }
    }

    /// An item as its own app describes it.
    struct Item {
        var id: CGWindowID
        var pid: pid_t
        var element: AXUIElement
        var frame: CGRect
        var label: String?
        var identifier: String?
        var isShown: Bool
    }

    // MARK: - Pure

    /// The slot an item sits in: same app, same place (the item's own frame is inset or outset by a point or so).
    public static func slot(for frame: CGRect, pid: pid_t, in slots: [Slot]) -> Slot? {
        slots.first { $0.pid == pid && $0.frame.width > 1 && abs($0.frame.midX - frame.midX) < 4 }
    }

    /// Whether what is in the slot is drawn: right of the « when there is one in that row.
    public static func isShown(_ slot: Slot, in slots: [Slot]) -> Bool {
        let row = slots.filter { abs($0.frame.minY - slot.frame.minY) < 2 }
        guard let more = row.first(where: { $0.pid == nil && $0.frame.width > 1 }) else { return true }
        return slot.frame.minX >= more.frame.maxX - 1
    }

    /// How wide the closed divider is: as wide as macOS takes (an item over half the display is dropped, and everything
    /// it was meant to push out stays in view), with room for the padding macOS adds.
    public static func closedDividerLength(displayWidth: CGFloat) -> CGFloat { (displayWidth / 2).rounded(.down) - 24 }

    /// The clock, Control Center and the front app's first menus are always there, so the divider need not fill this much.
    static let alwaysTaken: CGFloat = 120

    /// How many of those, side by side, it takes to fill the widest display's bar. One is enough on a MacBook's own
    /// screen; next to a wide one, or on a display the notch does not divide, tucked items would still find room.
    public static func closedDividerPieces(displayWidths: [CGFloat]) -> Int {
        guard let narrowest = displayWidths.min(), let widest = displayWidths.max(), narrowest > 0 else { return 1 }
        let piece = closedDividerLength(displayWidth: narrowest) + 16
        return min(OwnItems.Kind.dividers.count, max(1, Int(((widest - alwaysTaken) / piece).rounded(.up))))
    }

    /// The same number in the app and in the `spill` command, for as long as the item's app runs.
    static func id(pid: pid_t, index: Int) -> CGWindowID {
        CGWindowID(truncatingIfNeeded: pid) &* itemsPerApp &+ CGWindowID(min(index, Int(itemsPerApp) - 1))
    }

    // MARK: - Reading

    static func agentPID() -> pid_t? {
        NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier == agentID || $0.bundleURL?.lastPathComponent == "MenuBarAgent.app"
        }?.processIdentifier
    }

    static func slots(agent: pid_t) -> [Slot] {
        let app = AXUIElementCreateApplication(agent)
        AXUIElementSetMessagingTimeout(app, 0.5)
        let windows: [AXUIElement] = AXExtras.attribute(app, kAXWindowsAttribute) ?? []
        return windows.flatMap { window -> [Slot] in
            guard let bar = AXExtras.frame(of: window), bar.height < 80 else { return [] }
            let kids: [AXUIElement] = AXExtras.attribute(window, kAXChildrenAttribute) ?? []
            return kids.compactMap { kid in
                guard let frame = AXExtras.frame(of: kid) else { return nil }
                let inside: [AXUIElement] = AXExtras.attribute(kid, kAXChildrenAttribute) ?? []
                var pid: pid_t = 0
                if let first = inside.first { AXUIElementGetPid(first, &pid) }
                return Slot(frame: frame, pid: pid == 0 ? nil : pid)
            }
        }
    }

    /// Apps that had an item the last time every app was asked. Asking them all takes a while, so the frequent looks
    /// ask only these and the ones that have a slot.
    private static let known = Known()

    private final class Known: @unchecked Sendable {
        private let lock = NSLock()
        private var pids: Set<pid_t> = []
        func get() -> Set<pid_t> { lock.withLock { pids } }
        func set(_ new: Set<pid_t>) { lock.withLock { pids = new } }
    }

    /// Every item except those of `without` (Spill reads its own from AppKit: a process cannot wait for its own answer).
    static func items(everyApp: Bool, without own: pid_t) -> [Item] {
        guard AXIsProcessTrusted(), let agent = agentPID() else { return [] }
        let slots = slots(agent: agent)
        let running = NSWorkspace.shared.runningApplications.map(\.processIdentifier)
        var pids = Set(slots.compactMap(\.pid)).union([agent])
        pids.formUnion(everyApp ? Set(running) : known.get().intersection(running))
        pids.remove(own)
        var found: [Item] = []
        for pid in pids {
            for (index, extra) in AXExtras.extras(pid: pid).enumerated() where extra.frame.width > 1 {
                let place = slot(for: extra.frame, pid: pid, in: slots)
                // The « itself is one of MenuBarAgent's items, in a slot that names nobody.
                if pid == agent, place == nil { continue }
                // Without a slot the item is not in the bar at all; its frame is where it last was.
                let frame = place?.frame ?? CGRect(x: extra.frame.minX, y: extra.frame.minY - 3, width: extra.frame.width,
                                                   height: extra.frame.height + 6)
                found.append(Item(id: id(pid: pid, index: index), pid: pid, element: extra.element, frame: frame,
                                  label: extra.label, identifier: extra.identifier,
                                  isShown: place.map { isShown($0, in: slots) } ?? false))
            }
        }
        if everyApp { known.set(Set(found.map(\.pid))) }
        return found
    }

    /// Whether one of this process's own items, at `frame`, is drawn.
    static func isShown(own frame: CGRect) -> Bool {
        guard AXIsProcessTrusted(), let agent = agentPID() else { return false }
        let slots = slots(agent: agent)
        return slot(for: frame, pid: ProcessInfo.processInfo.processIdentifier, in: slots).map { isShown($0, in: slots) } ?? false
    }

    static func item(_ id: CGWindowID) -> Item? {
        items(everyApp: false, without: ProcessInfo.processInfo.processIdentifier).first { $0.id == id }
    }

    /// The bar's window on the display at `origin`, to take pictures from.
    static func barWindow(for frame: CGRect) -> WindowRecord? {
        guard let agent = agentPID() else { return nil }
        return Enumerator.windows().first { $0.pid == agent && $0.frame.height < 80 && $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
    }
}

/// Spill's own two status items. Up to macOS 15 their windows are in the window list under the number AppKit gives. On
/// macOS 26 that number is a stand-in (2³², more than a window number can be) and the real window is Control Center's,
/// found by its place. On macOS 27 there is no window: the place AppKit reports is all there is.
@MainActor
public enum OwnItems {
    public enum Kind: UInt32, CaseIterable, Sendable {
        case icon = 1, divider = 2
        /// More dividers, left of the first one (macOS 27 only, see `SharedBar.closedDividerPieces`).
        case divider2 = 3, divider3 = 4, divider4 = 5, divider5 = 6

        public static let dividers: [Kind] = [.divider, .divider2, .divider3, .divider4, .divider5]
    }

    private static var items: [Kind: NSStatusItem] = [:]
    private static var hosted: [Kind: CGWindowID] = [:]
    /// The windows on macOS 26, for reads off the main thread.
    nonisolated static let hostedIDs = IDs()

    final class IDs: @unchecked Sendable {
        private let lock = NSLock()
        private var ids: Set<CGWindowID> = []
        func get() -> Set<CGWindowID> { lock.withLock { ids } }
        func set(_ new: Set<CGWindowID>) { lock.withLock { ids = new } }
    }

    nonisolated static func standIn(_ kind: Kind) -> CGWindowID { 0xFFFF_FF00 + kind.rawValue }

    public static func register(_ item: NSStatusItem, as kind: Kind) {
        items[kind] = item
        hosted[kind] = nil
        hostedIDs.set(Set(hosted.values))
        // Known early, so that a read off the main thread does not take Spill's own items for someone else's.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { MainActor.assumeIsolated { _ = windowID(kind) } }
    }

    public static func unregister(_ kind: Kind) {
        items[kind] = nil
        hosted[kind] = nil
        hostedIDs.set(Set(hosted.values))
    }

    public static func windowID(_ kind: Kind) -> CGWindowID? {
        guard let window = items[kind]?.button?.window else { return nil }
        if SharedBar.isUsed { return standIn(kind) }
        if #available(macOS 26, *) {
            let row = Enumerator.windows().filter { $0.layer == Geometry.statusLayer }
            if let id = hosted[kind], row.contains(where: { $0.windowID == id }) { return id }
            let taken = Set(hosted.filter { $0.key != kind }.values)
            let id = frame(kind).flatMap { Geometry.hostedWindow(at: $0, in: row.filter { !taken.contains($0.windowID) }) }
            hosted[kind] = id
            hostedIDs.set(Set(hosted.values))
            return id
        }
        return window.windowNumber > 0 ? CGWindowID(exactly: window.windowNumber) : nil
    }

    /// Where AppKit says the item is, in CoreGraphics coordinates.
    public static func frame(_ kind: Kind) -> CGRect? {
        guard let window = items[kind]?.button?.window, let primary = NSScreen.screens.first else { return nil }
        return Geometry.cgRect(fromAppKit: window.frame, primaryHeight: primary.frame.height)
    }

    static func kind(of id: CGWindowID) -> Kind? { Kind.allCases.first { standIn($0) == id } }
}
