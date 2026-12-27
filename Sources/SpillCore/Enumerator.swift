import AppKit
import ApplicationServices
import CoreGraphics

/// Reads the live menu bar: displays, status item windows, their owners and accessibility labels.
/// Needs no permission for windows and frames; accessibility labels need Accessibility.
public enum Enumerator {
    public static let knownBarManagers: [String: String] = [
        "com.surteesstudios.Bartender": "Bartender",
        "com.jordanbaird.Ice": "Ice",
        "com.stonerl.Thaw": "Thaw",
        "com.thaw-app.Thaw": "Thaw",
        "com.dwarvesv.minimalbar": "Hidden Bar",
        "com.HyperartFlow.Barbee": "Barbee",
        "com.mortennn.Dozer": "Dozer",
    ]

    public static func displays() -> [DisplayGeometry] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        let primaryHeight = primary.frame.height
        return screens.map { s in
            let notchAK = s.spillNotch
            let menuBarHeight = max(s.frame.maxY - s.visibleFrame.maxY, s.safeAreaInsets.top, 24)
            return DisplayGeometry(
                frame: Geometry.cgRect(fromAppKit: s.frame, primaryHeight: primaryHeight),
                menuBarHeight: menuBarHeight,
                notch: notchAK.map { Geometry.cgRect(fromAppKit: $0, primaryHeight: primaryHeight) },
                name: s.localizedName
            )
        }
    }

    public static func windows() -> [WindowRecord] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { w in
            guard
                let id = w[kCGWindowNumber as String] as? Int,
                let pid = w[kCGWindowOwnerPID as String] as? Int,
                let layer = w[kCGWindowLayer as String] as? Int,
                let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: boundsDict)
            else { return nil }
            return WindowRecord(
                windowID: CGWindowID(id), pid: pid_t(pid),
                ownerName: w[kCGWindowOwnerName as String] as? String ?? "?",
                frame: frame,
                isOnScreen: w[kCGWindowIsOnscreen as String] as? Bool ?? false,
                layer: layer
            )
        }
    }

    /// All status items, sorted left to right. `withLabels` adds accessibility names (costs one AX
    /// round trip per owning app, with a short timeout so a hung app cannot stall us).
    /// `displays` lets a caller off the main thread pass in what it read on the main thread (NSScreen is main-thread only).
    public static func items(withLabels: Bool = true, displays given: [DisplayGeometry]? = nil) -> [MenuBarItem] {
        let displays = given ?? displays()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if SharedBar.isUsed { return sharedItems(everyApp: withLabels, displays: displays, ownPID: ownPID) }
        let ownWindows = OwnItems.hostedIDs.get()
        let records = Geometry.withoutGhosts(windows().filter { Geometry.isStatusItem($0, ownPID: ownPID) && !ownWindows.contains($0.windowID) })
        var labels: [pid_t: [AXExtra]] = [:]
        if withLabels, AXIsProcessTrusted() {
            for pid in Set(records.map(\.pid)) { labels[pid] = AXExtras.extras(pid: pid) }
            if #available(macOS 26, *) {
                // On macOS 26 Control Center owns every item's window; find the real app by frame.
                for app in NSWorkspace.shared.runningApplications where labels[app.processIdentifier] == nil {
                    labels[app.processIdentifier] = AXExtras.extras(pid: app.processIdentifier)
                }
            }
        }
        return records.map { r in
            var pid = r.pid
            var app = r.ownerName
            if !withLabels, let known = Hosted.shared.owner(of: r.windowID) {
                // macOS 26: the window is Control Center's; the last full read told whose item it is.
                pid = known.pid
                app = known.app
            }
            var match = labels[r.pid]?.first { AXExtras.matches($0.frame, r.frame) }
            if match == nil, #available(macOS 26, *) {
                for (otherPID, extras) in labels where otherPID != r.pid {
                    if let m = extras.first(where: { AXExtras.matches($0.frame, r.frame) }) {
                        match = m
                        pid = otherPID
                        app = NSRunningApplication(processIdentifier: otherPID)?.localizedName ?? app
                        break
                    }
                }
            }
            if withLabels, pid != r.pid { Hosted.shared.note(r.windowID, pid: pid, app: app) }
            let running = NSRunningApplication(processIdentifier: pid)
            return MenuBarItem(
                windowID: r.windowID, pid: pid, app: app,
                bundleID: running?.bundleIdentifier,
                name: match?.label, identifier: match?.identifier,
                frame: r.frame, isOnScreen: r.isOnScreen,
                state: Geometry.state(frame: r.frame, isOnScreen: r.isOnScreen, displays: displays)
            )
        }
        .sorted { ($0.frame.minX, $0.windowID) < ($1.frame.minX, $1.windowID) }
    }

    /// Which app each of Control Center's windows shows an item of (macOS 26).
    private final class Hosted: @unchecked Sendable {
        static let shared = Hosted()
        private let lock = NSLock()
        private var owners: [CGWindowID: (pid: pid_t, app: String)] = [:]
        func owner(of id: CGWindowID) -> (pid: pid_t, app: String)? { lock.withLock { owners[id] } }
        func note(_ id: CGWindowID, pid: pid_t, app: String) { lock.withLock { owners[id] = (pid, app) } }
    }

    /// The items on macOS 27 (see `SharedBar`).
    private static func sharedItems(everyApp: Bool, displays: [DisplayGeometry], ownPID: pid_t) -> [MenuBarItem] {
        SharedBar.items(everyApp: everyApp, without: ownPID).map { item in
            let running = NSRunningApplication(processIdentifier: item.pid)
            return MenuBarItem(
                windowID: item.id, pid: item.pid, app: running?.localizedName ?? "?", bundleID: running?.bundleIdentifier,
                name: item.label, identifier: item.identifier, frame: item.frame, isOnScreen: item.isShown,
                state: item.isShown ? Geometry.state(frame: item.frame, isOnScreen: true, displays: displays) : .hidden
            )
        }
        .sorted { ($0.frame.minX, $0.windowID) < ($1.frame.minX, $1.windowID) }
    }

    public static func item(windowID: CGWindowID) -> MenuBarItem? {
        items(withLabels: false).first { $0.windowID == windowID }
    }

    public static func otherBarManagers() -> [String] {
        let names = NSWorkspace.shared.runningApplications.compactMap { app -> String? in
            guard let id = app.bundleIdentifier else { return nil }
            return knownBarManagers.first { id.hasPrefix($0.key) }?.value
        }
        return Array(Set(names)).sorted()
    }

    public static func snapshot(displays given: [DisplayGeometry]? = nil) -> Snapshot {
        let displays = given ?? displays()
        return Snapshot(
            displays: displays,
            items: items(displays: displays),
            permissions: .init(accessibility: AXIsProcessTrusted(), screenRecording: CGPreflightScreenCaptureAccess()),
            otherBarManagers: otherBarManagers()
        )
    }

    /// Right edge of the frontmost app's menus, so a shown item is never dropped under them.
    public static func appMenuMaxX() -> CGFloat? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.menuBarOwningApplication else { return nil }
        let el = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(el, 0.25)
        guard let bar: AXUIElement = AXExtras.attribute(el, kAXMenuBarAttribute) else { return nil }
        let kids: [AXUIElement] = AXExtras.attribute(bar, kAXChildrenAttribute) ?? []
        return kids.compactMap { AXExtras.frame(of: $0)?.maxX }.max()
    }
}

/// One child of an app's `AXExtrasMenuBar`.
public struct AXExtra {
    public var element: AXUIElement
    public var frame: CGRect
    public var label: String?
    public var identifier: String?
}

public enum AXExtras {
    static func attribute<T>(_ el: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, name as CFString, &value) == .success, let value else { return nil }
        return value as? T
    }

    static func frame(of el: AXUIElement) -> CGRect? {
        guard let p: AXValue = attribute(el, kAXPositionAttribute), let s: AXValue = attribute(el, kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(p, .cgPoint, &point), AXValueGetValue(s, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    public static func extras(pid: pid_t) -> [AXExtra] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let bar: AXUIElement = attribute(app, "AXExtrasMenuBar") else { return [] }
        let kids: [AXUIElement] = attribute(bar, kAXChildrenAttribute) ?? []
        return kids.compactMap { kid in
            guard let f = frame(of: kid) else { return nil }
            // On macOS 27 the system's own items come wrapped in a group that carries no name.
            let role: String? = SharedBar.isUsed ? attribute(kid, kAXRoleAttribute) : nil
            let inside: [AXUIElement] = role == kAXGroupRole ? attribute(kid, kAXChildrenAttribute) ?? [] : []
            let el = inside.first ?? kid
            let label: String? = [attribute(el, kAXDescriptionAttribute), attribute(el, kAXTitleAttribute),
                                  attribute(el, kAXHelpAttribute)]
                .compactMap { (s: String?) in s }
                .first { !$0.isEmpty }
            return AXExtra(element: el, frame: f, label: label, identifier: attribute(el, kAXIdentifierAttribute))
        }
    }

    /// An accessibility frame is the item's content, inset inside its window, so match on the centre.
    static func matches(_ ax: CGRect, _ window: CGRect) -> Bool {
        ax.midX >= window.minX && ax.midX <= window.maxX && ax.width <= window.width + 2
    }

    /// AXPress on the item, wherever it is. Used when the item cannot be brought into view.
    @discardableResult
    public static func press(_ item: MenuBarItem) -> Bool {
        perform(kAXPressAction, on: item)
    }

    /// The menu a right click opens, where the item offers it.
    static func showMenu(_ item: MenuBarItem) -> Bool { perform(kAXShowMenuAction, on: item) }

    private static func perform(_ action: String, on item: MenuBarItem) -> Bool {
        let found = SharedBar.isUsed ? SharedBar.item(item.windowID)?.element
            : extras(pid: item.pid).first(where: { matches($0.frame, item.frame) })?.element
        guard let el = found else { return false }
        guard SharedBar.isUsed else { return AXUIElementPerformAction(el, action as CFString) == .success }
        AXUIElementSetMessagingTimeout(el, 0.5)
        // An app that opens a menu answers only once the menu has closed: no answer in time means it opened.
        let result = AXUIElementPerformAction(el, action as CFString)
        return result == .success || result == .cannotComplete
    }
}

extension NSScreen {
    /// The camera housing in AppKit coordinates, or nil. `defaults write com.entropinia.spill debugFakeNotch -bool YES`
    /// pretends the main display has one (as wide as a 14" MacBook's, as tall as the menu bar), so the notch
    /// behaviour can be tried on a display without one.
    public var spillNotch: CGRect? {
        if let real = Geometry.notchRect(screenFrame: frame, topLeft: auxiliaryTopLeftArea, topRight: auxiliaryTopRightArea,
                                         safeTop: safeAreaInsets.top) {
            return real
        }
        guard UserDefaults.standard.bool(forKey: "debugFakeNotch"), self == NSScreen.screens.first else { return nil }
        let height = max(frame.maxY - visibleFrame.maxY, 24)
        let width: CGFloat = 186
        return CGRect(x: frame.midX - width / 2, y: frame.maxY - height, width: width, height: height)
    }
}
