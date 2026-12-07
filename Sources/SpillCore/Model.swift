import CoreGraphics
import Foundation

/// One window from the WindowServer list, reduced to what Spill needs.
public struct WindowRecord: Codable, Equatable, Sendable {
    public var windowID: CGWindowID
    public var pid: pid_t
    public var ownerName: String
    public var frame: CGRect
    public var isOnScreen: Bool
    public var layer: Int

    public init(windowID: CGWindowID, pid: pid_t, ownerName: String, frame: CGRect, isOnScreen: Bool, layer: Int) {
        self.windowID = windowID
        self.pid = pid
        self.ownerName = ownerName
        self.frame = frame
        self.isOnScreen = isOnScreen
        self.layer = layer
    }
}

/// A display, in CoreGraphics global coordinates (origin top-left of the primary display).
public struct DisplayGeometry: Codable, Equatable, Sendable {
    public var frame: CGRect
    public var menuBarHeight: CGFloat
    /// The camera housing, if the display has one.
    public var notch: CGRect?
    public var name: String

    public init(frame: CGRect, menuBarHeight: CGFloat, notch: CGRect?, name: String) {
        self.frame = frame
        self.menuBarHeight = menuBarHeight
        self.notch = notch
        self.name = name
    }
}

/// Where a status item currently is from the user's point of view.
public enum ItemState: String, Codable, Sendable {
    /// Drawn in the menu bar and clickable.
    case visible
    /// Laid out under (or partly under) the camera housing.
    case behindNotch
    /// Not drawn at all: pushed off-screen or behind the app menus (by macOS or by another bar manager).
    case hidden

    public var isReachable: Bool { self == .visible }
}

/// A menu bar extra (status item) as Spill sees it.
public struct MenuBarItem: Codable, Equatable, Sendable, Identifiable {
    public var id: CGWindowID { windowID }
    public var windowID: CGWindowID
    public var pid: pid_t
    /// Owning app's name (window owner).
    public var app: String
    public var bundleID: String?
    /// Accessibility label of the item when known ("Wi‑Fi", "Battery").
    public var name: String?
    /// Accessibility identifier when known ("com.apple.menuextra.clock").
    public var identifier: String?
    public var frame: CGRect
    public var isOnScreen: Bool
    public var state: ItemState

    public init(windowID: CGWindowID, pid: pid_t, app: String, bundleID: String? = nil, name: String? = nil,
                identifier: String? = nil, frame: CGRect, isOnScreen: Bool, state: ItemState) {
        self.windowID = windowID
        self.pid = pid
        self.app = app
        self.bundleID = bundleID
        self.name = name
        self.identifier = identifier
        self.frame = frame
        self.isOnScreen = isOnScreen
        self.state = state
    }

    /// What to call the item in the UI and the CLI.
    public var displayName: String {
        if let name, !name.isEmpty, name != app { return "\(app) – \(name)" }
        return app
    }

    /// System items Spill never moves: the ones macOS lets nobody move, and everything SystemUIServer owns (Siri,
    /// Time Machine…). A synthetic drag never moves those, and SystemUIServer takes the press as a click on Siri,
    /// so every attempt to tuck one opened Siri.
    public var isImmovable: Bool {
        if bundleID == "com.apple.systemuiserver" || app == "SystemUIServer" { return true }
        guard let identifier else { return false }
        return identifier == "com.apple.menuextra.clock" || identifier == "com.apple.menuextra.controlcenter"
            || isRecordingIndicator
    }

    /// macOS's "Microphone / Screen Recording is in use" item: it comes and goes on its own, so it is never a
    /// place to put anything next to and never something to tuck.
    public var isRecordingIndicator: Bool { identifier == "com.apple.menuextra.audiovideo" }

    /// The recording indicator while it is off: Control Center keeps its window around, off screen and with no
    /// accessibility element, so it has neither label nor identifier. Only meaningful on a read with labels.
    public var isIdleIndicator: Bool {
        bundleID == "com.apple.controlcenter" && identifier == nil && (name ?? "").isEmpty && !isOnScreen
    }
}

/// Everything `spill list --json` prints.
public struct Snapshot: Codable, Sendable {
    public var displays: [DisplayGeometry]
    public var items: [MenuBarItem]
    public var permissions: Permissions
    /// Other bar managers that are running and also move items (Bartender, Ice, Thaw, Hidden Bar...).
    public var otherBarManagers: [String]

    public struct Permissions: Codable, Sendable {
        public var accessibility: Bool
        public var screenRecording: Bool

        public init(accessibility: Bool, screenRecording: Bool) {
            self.accessibility = accessibility
            self.screenRecording = screenRecording
        }
    }

    public init(displays: [DisplayGeometry], items: [MenuBarItem], permissions: Permissions, otherBarManagers: [String]) {
        self.displays = displays
        self.items = items
        self.permissions = permissions
        self.otherBarManagers = otherBarManagers
    }

    public var hiddenCount: Int { items.filter { !$0.state.isReachable }.count }
}
