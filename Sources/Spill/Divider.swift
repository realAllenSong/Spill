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
    /// macOS 27: further pieces, left of the first.
    private var more: [(kind: OwnItems.Kind, item: NSStatusItem)] = []
    private var screens: NSObjectProtocol?

    init() {
        item = NSStatusBar.system.statusItem(withLength: Self.openLength)
        item.autosaveName = Self.autosaveName
        item.button?.image = nil
        item.button?.isEnabled = false
        OwnItems.register(item, as: .divider)
        guard SharedBar.isUsed else { return }
        matchDisplays()
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.matchDisplays()
                self.setOpen(self.isOpen)
            }
        }
    }

    /// macOS 27: as many pieces as the widest display needs. A new one appears at the far left, beyond the tucked items,
    /// and is lined up with the others the next time the divider is placed.
    private func matchDisplays() {
        let wanted = SharedBar.closedDividerPieces(displayWidths: NSScreen.screens.map(\.frame.width)) - 1
        while more.count < wanted {
            let kind = OwnItems.Kind.dividers[more.count + 1]
            let piece = NSStatusBar.system.statusItem(withLength: Self.openLength)
            piece.autosaveName = "\(Self.autosaveName)\(more.count + 2)"
            piece.button?.image = nil
            piece.button?.isEnabled = false
            OwnItems.register(piece, as: kind)
            more.append((kind, piece))
        }
        while more.count > max(0, wanted), let last = more.popLast() {
            OwnItems.unregister(last.kind)
            NSStatusBar.system.removeStatusItem(last.item)
        }
    }

    var moreWindowIDs: [CGWindowID] { more.compactMap { OwnItems.windowID($0.kind) } }

    var windowID: CGWindowID? { OwnItems.windowID(.divider) }

    func setOpen(_ open: Bool) {
        isOpen = open
        let narrowest = NSScreen.screens.map(\.frame.width).min() ?? 1440
        let closed = SharedBar.isUsed ? SharedBar.closedDividerLength(displayWidth: narrowest) : Self.closedLength
        item.length = open ? Self.openLength : closed
        for piece in more { piece.item.length = open ? Self.openLength : closed }
    }

    func remove() {
        if let screens { NotificationCenter.default.removeObserver(screens) }
        for piece in more { NSStatusBar.system.removeStatusItem(piece.item) }
        NSStatusBar.system.removeStatusItem(item)
    }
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
