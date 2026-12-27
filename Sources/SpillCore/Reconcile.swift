import CoreGraphics

/// What Spill decides the menu bar needs, from one look at it. Every trigger (launch, wake, a display coming or
/// going, an app starting or quitting, the slow timer) asks this one question, so the answer cannot depend on
/// which event happened or in what order: the same menu bar and the same choices always give the same steps.
/// It reads nothing from the system, which is what lets the tests walk through every situation.
public enum Reconcile {
    /// Spill's divider: the status item that, closed, pushes everything on its left off the screen.
    public enum Divider: Equatable, Sendable {
        case missing
        case open(CGRect)
        case closed(CGRect)
    }

    public struct Look: Sendable {
        public var items: [MenuBarItem]
        public var stored: [String: Placement]
        /// The menu bar is on a display with a notch (Spill stands aside on any other).
        public var notched: Bool
        public var divider: Divider
        public var iconVisible: Bool
        /// Keys of the items that were in view at the previous look.
        public var lastVisible: Set<String>
        /// Items already let out on this external display. One that is still behind the divider after that has no
        /// room in the menu bar, and opening the divider again would not change it.
        public var released: Set<CGWindowID>
        /// False on macOS 27: an item out of sight is still listed at some place in the bar, often on top of the closed
        /// divider, so its place does not say which side of it the item is on.
        public var placesKnown: Bool
        /// Items there were at the previous look. Only used where places are not known.
        public var seen: Set<CGWindowID>

        public init(items: [MenuBarItem], stored: [String: Placement], notched: Bool, divider: Divider,
                    iconVisible: Bool, lastVisible: Set<String>, released: Set<CGWindowID> = [], placesKnown: Bool = true, seen: Set<CGWindowID> = []) {
            self.items = items
            self.stored = stored
            self.notched = notched
            self.divider = divider
            self.iconVisible = iconVisible
            self.lastVisible = lastVisible
            self.released = released
            self.placesKnown = placesKnown
            self.seen = seen
        }

        /// Whether the divider, closed at `d`, holds this item out of sight.
        func isBehind(_ item: MenuBarItem, _ d: CGRect) -> Bool {
            item.frame.maxX <= d.minX + 1 || (!placesKnown && item.state == .hidden)
        }
    }

    public enum Step: Equatable, Sendable {
        /// Put Spill's icon back in the last slot before the notch.
        case placeIcon
        /// Open the divider so that everything behind it is back in the menu bar, in the order it already has.
        case release
        /// Bring an item the user keeps in the menu bar out from behind the divider.
        case untuck(CGWindowID)
        /// Open the divider, place it at the left edge of what stays, tuck these items in view, close it.
        case tuck([CGWindowID])
    }

    /// The user is choosing a new place for `item`. A Hidden one stayed behind the divider on an external display, so it does
    /// not count as let out: set to Spill there, it has yet to come into the menu bar.
    public static func released(_ before: Set<CGWindowID>, choosing item: MenuBarItem, was old: Placement?) -> Set<CGWindowID> {
        old == .hidden ? before.subtracting([item.windowID]) : before
    }

    public static func plan(_ look: Look) -> [Step] {
        var steps: [Step] = []
        if !look.iconVisible { steps.append(.placeIcon) }
        let keptOut = { (item: MenuBarItem) in Arrangement.keptOut(look.stored[item.key], notched: look.notched) }

        // Behind a closed divider but meant for the menu bar.
        if case .closed(let d) = look.divider {
            let out = look.items.filter { look.isBehind($0, d) && !keptOut($0) && !$0.isImmovable }
            if look.notched {
                // An app that restarted: macOS puts its item at the far left, behind the divider.
                // On macOS 27 an app with long menus also pushes items out of sight for a while; those come back by
                // themselves and are not dragged (that takes the real pointer). A restarted app's item is a new one.
                steps += out.filter { look.lastVisible.contains($0.key) && ($0.frame.maxX <= d.minX + 1 || !look.seen.contains($0.windowID)) }.map { .untuck($0.windowID) }
            } else if out.contains(where: { !look.released.contains($0.windowID) }) {
                // On an external display Spill stands aside. The items are not dragged out one by one, which
                // shuffled them: the divider opens and they are where they were. Hidden ones go straight back.
                let hidden = look.items.filter { keptOut($0) && !$0.isImmovable && !$0.isRecordingIndicator }
                steps.append(.release)
                if !hidden.isEmpty { steps.append(.tuck(hidden.map(\.windowID))) }
                return steps
            }
        }

        // The divider was left open in the middle of the row (a move failed on the notch just before the display was
        // connected): the same tidying up, once.
        if case .open(let d) = look.divider, !look.notched, look.released.isEmpty {
            let hidden = look.items.filter { keptOut($0) && !$0.isImmovable && !$0.isRecordingIndicator }
            if hidden.isEmpty, look.items.contains(where: { $0.state == .visible && $0.frame.maxX <= d.minX + 1 }) { steps.append(.release) }
        }

        let movable = look.items.filter { !$0.isImmovable && !$0.isRecordingIndicator }
        let toTuck = movable.filter { $0.state == .visible && keptOut($0) }.map(\.windowID)
        if !toTuck.isEmpty || dividerOwed(look, movable: movable, keptOut: keptOut) {
            steps.append(.tuck(toTuck))
        }
        return steps
    }

    /// Items are meant to be tucked but no closed divider holds them: the divider is missing or open (Spill
    /// started on an external display, or a move failed), or it is closed but left one of them on its right,
    /// out of sight only because the notch or the app menus happen to cover it.
    static func dividerOwed(_ look: Look, movable: [MenuBarItem], keptOut: (MenuBarItem) -> Bool) -> Bool {
        let tucked = movable.filter(keptOut)
        guard !tucked.isEmpty else { return false }
        switch look.divider {
        case .missing, .open: return true
        case .closed(let d): return tucked.contains { !look.isBehind($0, d) && $0.state != .visible && $0.frame.minX > 0 && $0.frame.minX >= d.maxX - 1 }
        }
    }
}
