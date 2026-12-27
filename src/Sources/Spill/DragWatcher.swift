import AppKit
import SpillCore
import SwiftUI

/// Notices when the user Command-drags a menu bar item and lets go of it on Spill's icon:
/// that is "put this one in Spill". While the drag is on, a small hint says where to drop.
@MainActor
final class DragWatcher {
    private let dropZones: () -> [NSRect]
    private let onHint: (Bool) -> Void
    private let onDrop: (CGWindowID) -> Void
    private var monitor: Any?
    private var dragging: CGWindowID?
    private var start = NSPoint.zero
    private var hinted = false
    private var zonesAtStart: [NSRect] = []

    init(dropZones: @escaping () -> [NSRect], onHint: @escaping (Bool) -> Void, onDrop: @escaping (CGWindowID) -> Void) {
        self.dropZones = dropZones
        self.onHint = onHint
        self.onDrop = onDrop
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let type = event.type, flags = event.modifierFlags
            Task { @MainActor in self?.handle(type, command: flags.contains(.command)) }
        }
    }

    deinit { if let monitor { NSEvent.removeMonitor(monitor) } }

    private func handle(_ type: NSEvent.EventType, command: Bool) {
        let p = NSEvent.mouseLocation
        // Spill's own moves are Command-drags too; they are not the user's.
        if Date().timeIntervalSince(ItemDriver.shared.lastSyntheticEvent) < 0.4 {
            if hinted { onHint(false) }
            dragging = nil
            hinted = false
            return
        }
        switch type {
        case .leftMouseDown:
            dragging = nil
            hinted = false
            guard command, let primary = NSScreen.screens.first else { return }
            let cg = CGPoint(x: p.x, y: primary.frame.height - p.y)
            if let item = Enumerator.items(withLabels: false).first(where: { $0.state == .visible && $0.frame.contains(cg) }) {
                dragging = item.windowID
                start = p
                zonesAtStart = dropZones()
                NSLog("Spill: drag started on %@", item.displayName)
            }
        case .leftMouseDragged:
            guard dragging != nil, !hinted, hypot(p.x - start.x, p.y - start.y) > 10 else { return }
            hinted = true
            onHint(true)
        case .leftMouseUp:
            guard let id = dragging else { return }
            dragging = nil
            let wasHinted = hinted
            hinted = false
            // While the item is dragged the icons around it slide aside, so the icon may no longer be under the
            // pointer when it is released: accept where the drop zones were at the start as well as where they are now.
            let near = (zonesAtStart + dropZones()).contains { $0.contains(p) }
            NSLog("Spill: drag ended at %.0f,%.0f, in a drop zone: %@", p.x, p.y, near ? "yes" : "no")
            if near { onDrop(id) } else if wasHinted { onHint(false) }
        default: break
        }
    }
}

/// The drop zone that opens like a mouth while a menu bar item is dragged: under the icon on a display without a
/// notch, out of the notch itself on a display with one. It swallows the item and closes.
@MainActor
final class MouthState: ObservableObject {
    @Published var open = false
    @Published var swallowed = false
}

final class HintWindow: NSPanel {
    private let state = MouthState()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Opens the mouth: under `icon`, or out of `notch` when the icon's screen has one.
    @MainActor
    func open(under icon: NSRect, notch: NSRect?) {
        let width: CGFloat = 260, height: CGFloat = notch == nil ? 86 : 96
        let x = (notch?.midX ?? icon.midX) - width / 2
        let top = notch?.maxY ?? icon.minY + 2
        state.open = false
        state.swallowed = false
        let menuBar = NSScreen.screens.first { notch.map($0.frame.intersects) ?? false }.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 0
        contentView = NSHostingView(rootView: MouthView(state: state, notch: notch.map { ($0.width, max($0.height, menuBar)) }))
        setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
        orderFrontRegardless()
        DispatchQueue.main.async { withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { self.state.open = true } }
    }

    /// Closes it; after a drop it first swallows.
    @MainActor
    func close(swallowed: Bool) {
        guard isVisible else { return }
        if swallowed { withAnimation(.easeIn(duration: 0.16)) { state.swallowed = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + (swallowed ? 0.35 : 0)) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) { self.state.open = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.orderOut(nil) }
        }
    }
}

struct MouthView: View {
    @ObservedObject var state: MouthState
    var notch: (width: CGFloat, height: CGFloat)?

    var body: some View {
        let island = notch != nil
        VStack(spacing: 6) {
            Image(systemName: state.swallowed ? "checkmark" : "arrow.down")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.seal)
                .scaleEffect(state.swallowed ? 1.2 : 1)
            Text(tr(state.swallowed ? "In Spill" : "Drop it here"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(island ? Color.white.opacity(0.85) : Color.ink)
        }
        .padding(.top, island ? (notch!.height + 10) : 14 + PopoverShape.arrowHeight)
        .frame(width: 260, height: island ? 96 : 86, alignment: .top)
        .background {
            if let notch {
                IslandShape(notchWidth: notch.width, barHeight: notch.height).fill(Color.black)
            } else {
                PopoverShape(arrowX: 130, radius: 18).fill(Color.paper)
                    .overlay(PopoverShape(arrowX: 130, radius: 18).stroke(Color.rule, lineWidth: 1))
            }
        }
        // The mouth: grows open from the top, squeezes when it swallows, closes back up.
        .scaleEffect(x: state.open ? 1 : 0.4, y: state.open ? (state.swallowed ? 0.82 : 1) : 0.05, anchor: .top)
        .opacity(state.open ? 1 : 0)
    }
}
