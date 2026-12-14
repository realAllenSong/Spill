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

        public init(items: [MenuBarItem], stored: [String: Placement], notched: Bool, divider: Divider,
                    iconVisible: Bool, lastVisible: Set<String>) {
            self.items = items
            self.stored = stored
            self.notched = notched
            self.divider = divider
            self.iconVisible = iconVisible
            self.lastVisible = lastVisible
        }
    }

    public enum Step: Equatable, Sendable {
        /// Put Spill's icon back in the last slot before the notch.
        case placeIcon
        /// Bring an item the user keeps in the menu bar out from behind the divider.
        case untuck(CGWindowID)
        /// Open the divider, place it at the left edge of what stays, tuck these items in view, close it.
        case tuck([CGWindowID])
    }

    public static func plan(_ look: Look) -> [Step] {
        var steps: [Step] = []
        if !look.iconVisible { steps.append(.placeIcon) }
        let keptOut = { (item: MenuBarItem) in Arrangement.keptOut(look.stored[item.key], notched: look.notched) }

        // Behind a closed divider but meant for the menu bar: on an external display everything but Hidden (Spill
        // stands aside there, whatever was tucked on the notch comes back, chosen or not); on the notch an app
        // that restarted (macOS puts its item at the far left, behind the divider).
        if case .closed(let d) = look.divider {
            for item in look.items where item.frame.maxX <= d.minX + 1 && !keptOut(item) && !item.isImmovable
                && (!look.notched || look.lastVisible.contains(item.key) || look.stored[item.key] == .spill) {
                steps.append(.untuck(item.windowID))
            }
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
        case .closed(let d): return tucked.contains { $0.state != .visible && $0.frame.minX > 0 && $0.frame.minX >= d.maxX - 1 }
        }
    }
}
