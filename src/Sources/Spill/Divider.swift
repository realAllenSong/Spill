import AppKit
import SpillCore

/// Spill's invisible divider: a status item with no picture. Closed it is 10 000 points wide, which pushes
/// every item left of it out of sight (the way Ice and Bartender hide items); open it is a few points wide.
@MainActor
final class Divider: DividerControl {
    static let autosaveName = "SpillDivider"
    static let openLength: CGFloat = 8
    static let closedLength: CGFloat = 10_000

    private let item: NSStatusItem
    private(set) var isOpen = true

    init() {
        item = NSStatusBar.system.statusItem(withLength: Self.openLength)
        item.autosaveName = Self.autosaveName
        item.button?.image = nil
        item.button?.isEnabled = false
        OwnItems.register(item, as: .divider)
    }

    var windowID: CGWindowID? { OwnItems.windowID(.divider) }

    func setOpen(_ open: Bool) {
        isOpen = open
        let display = item.button?.window?.screen ?? NSScreen.screens.first
        let closed = SharedBar.isUsed ? SharedBar.closedDividerLength(displayWidth: display?.frame.width ?? 1440) : Self.closedLength
        item.length = open ? Self.openLength : closed
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }
}

/// A black shape over the top of the main display where a MacBook's camera housing would be. Only drawn with
/// `debugFakeNotch`, so the notch behaviour can be tried, and seen, on an external display.
final class FakeNotchWindow: NSWindow {
    init(notch: NSRect) {
        super.init(contentRect: notch, styleMask: [.borderless], backing: .buffered, defer: false)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView(frame: NSRect(origin: .zero, size: notch.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        view.layer?.cornerRadius = 9
        view.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        contentView = view
        setFrame(notch, display: true)
        orderFrontRegardless()
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
