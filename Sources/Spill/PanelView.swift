import AppKit
import Combine
import SpillCore
import SwiftUI

/// A rounded sheet of paper with a small arrow pointing up at Spill's icon.
struct PopoverShape: Shape {
    var arrowX: CGFloat?
    var radius: CGFloat = 14
    static let arrowHeight: CGFloat = 7
    var arrowWidth: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let top = rect.minY + (arrowX == nil ? 0 : Self.arrowHeight)
        let r = radius
        p.move(to: CGPoint(x: rect.minX + r, y: top))
        if let ax = arrowX {
            let x = min(max(ax, rect.minX + r + arrowWidth / 2), rect.maxX - r - arrowWidth / 2)
            p.addLine(to: CGPoint(x: x - arrowWidth / 2, y: top))
            p.addQuadCurve(to: CGPoint(x: x, y: rect.minY + 0.5), control: CGPoint(x: x - 1.5, y: rect.minY + 1.5))
            p.addQuadCurve(to: CGPoint(x: x + arrowWidth / 2, y: top), control: CGPoint(x: x + 1.5, y: rect.minY + 1.5))
        }
        p.addLine(to: CGPoint(x: rect.maxX - r, y: top))
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: top), tangent2End: CGPoint(x: rect.maxX, y: top + r), radius: r)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY), radius: r)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r), radius: r)
        p.addLine(to: CGPoint(x: rect.minX, y: top + r))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: top), tangent2End: CGPoint(x: rect.minX + r, y: top), radius: r)
        p.closeSubpath()
        return p
    }
}

/// The notch, grown: a neck exactly as wide as the camera housing through the menu bar, then a body below
/// the menu bar, joined by small concave fillets so it reads as one black shape with the notch.
struct IslandShape: Shape {
    var notchWidth: CGFloat
    var barHeight: CGFloat
    var radius: CGFloat = 26
    var fillet: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX
        let nl = cx - notchWidth / 2, nr = cx + notchWidth / 2
        let bh = barHeight, f = fillet, r = radius
        p.move(to: CGPoint(x: nl, y: rect.minY))
        p.addLine(to: CGPoint(x: nr, y: rect.minY))
        p.addLine(to: CGPoint(x: nr, y: bh - f))
        p.addQuadCurve(to: CGPoint(x: nr + f, y: bh), control: CGPoint(x: nr, y: bh))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: bh))
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: bh), tangent2End: CGPoint(x: rect.maxX, y: bh + r), radius: r)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY), radius: r)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r), radius: r)
        p.addLine(to: CGPoint(x: rect.minX, y: bh + r))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: bh), tangent2End: CGPoint(x: rect.minX + r, y: bh), radius: r)
        p.addLine(to: CGPoint(x: nl - f, y: bh))
        p.addQuadCurve(to: CGPoint(x: nl, y: bh - f), control: CGPoint(x: nl, y: bh))
        p.closeSubpath()
        return p
    }
}

/// How the panel is presented: a paper popover pointing at Spill's icon, or, on a display with a notch,
/// an island that grows out of the notch.
enum PanelStyle: Equatable {
    case popover(arrowX: CGFloat?)
    case island(notchWidth: CGFloat, barHeight: CGFloat)
}

/// Catches clicks on a tile (SwiftUI has no right-click action) and drags of it: the tile follows the pointer,
/// and letting go in the menu bar puts the item back there.
struct ClickCatcher: NSViewRepresentable {
    var onClick: (CGMouseButton) -> Void
    var onDrag: (CGSize) -> Void = { _ in }
    var onRelease: (NSPoint) -> Void = { _ in }

    func makeNSView(context: Context) -> NSView { View(owner: self) }
    func updateNSView(_ view: NSView, context: Context) { (view as? View)?.owner = self }

    final class View: NSView {
        var owner: ClickCatcher
        private var start: NSPoint?
        private var dragged = false
        init(owner: ClickCatcher) {
            self.owner = owner
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            NSLog("Spill: mouse down on a tile")
            start = NSEvent.mouseLocation
            dragged = false
        }
        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            let p = NSEvent.mouseLocation
            if hypot(p.x - start.x, p.y - start.y) > 6 { dragged = true }
            if dragged { owner.onDrag(CGSize(width: p.x - start.x, height: start.y - p.y)) }
        }
        override func mouseUp(with event: NSEvent) {
            defer { start = nil; dragged = false }
            if dragged {
                owner.onRelease(NSEvent.mouseLocation)
                return
            }
            guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
            owner.onClick(event.modifierFlags.contains(.control) ? .right : .left)
        }
        override func rightMouseUp(with event: NSEvent) { owner.onClick(.right) }
    }
}

/// True when `p` is in a menu bar (the band at the top of a screen).
func isInMenuBar(_ p: NSPoint) -> Bool {
    NSScreen.screens.contains { s in
        let bar = max(s.frame.maxY - s.visibleFrame.maxY, s.safeAreaInsets.top, 24)
        return p.x >= s.frame.minX && p.x <= s.frame.maxX && p.y >= s.frame.maxY - bar - 6 && p.y <= s.frame.maxY + 1
    }
}

/// An item's real picture: silhouettes in ink, coloured icons as captured.
struct ItemImage: View {
    var entry: Entry
    var maxWidth: CGFloat
    var maxHeight: CGFloat

    var body: some View {
        Image(nsImage: entry.image)
            .renderingMode(entry.image.isTemplate ? .template : .original)
            .interpolation(.high)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(Color.ink)
            .frame(maxWidth: maxWidth, maxHeight: maxHeight)
    }
}

/// One tucked item: its real picture, its name, a soft highlight and a small seal on hover.
struct TileView: View {
    var entry: Entry
    var onClick: (CGMouseButton) -> Void
    var onDragOut: () -> Void = {}
    @State private var hover = false
    @State private var offset = CGSize.zero

    var body: some View {
        VStack(spacing: 5) {
            ItemImage(entry: entry, maxWidth: 44, maxHeight: 24).frame(width: 44, height: 28)
            // A single long word (GlobalProtect) shrinks a little, then loses its middle, instead of breaking mid-word.
            let oneWord = !entry.item.shortName.contains(" ")
            Text(entry.item.shortName)
                .font(.system(size: 10))
                .foregroundStyle(hover ? Color.ink : Color.muted)
                .multilineTextAlignment(.center)
                .lineLimit(oneWord ? 1 : 2)
                .minimumScaleFactor(oneWord ? 0.8 : 1)
                .truncationMode(oneWord ? .middle : .tail)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.top, 6)
        .frame(width: 64, height: 66)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.ink.opacity(hover ? 0.07 : 0)))
        .overlay(alignment: .bottom) {
            Circle().fill(Color.seal).frame(width: 3, height: 3).opacity(hover ? 1 : 0).offset(y: 5)
        }
        .scaleEffect(offset == .zero ? 1 : 1.12)
        .offset(offset)
        .zIndex(offset == .zero ? 0 : 1)
        .overlay(ClickCatcher(onClick: onClick, onDrag: { offset = $0 }, onRelease: { p in
            if isInMenuBar(p) {
                onDragOut()
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { offset = .zero }
            }
        }).offset(offset))
        .onHover { hover = $0 }
        .help(entry.item.displayName)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.item.displayName)
        .accessibilityAddTraits(.isButton)
    }
}

/// The panel under Spill's icon: one plain sentence, the tucked items, a quiet footer.
struct PanelView: View {
    @ObservedObject var library: Library
    var style: PanelStyle
    var pick: (MenuBarItem, CGMouseButton) -> Void
    var dragOut: (MenuBarItem) -> Void
    var close: () -> Void
    var openSettings: () -> Void
    var fix: (Library.Note.Action) -> Void
    @ObservedObject var motion: PanelMotion
    @ObservedObject private var updater = Updater.shared

    init(library: Library, style: PanelStyle, motion: PanelMotion = PanelMotion(shown: true),
         pick: @escaping (MenuBarItem, CGMouseButton) -> Void, dragOut: @escaping (MenuBarItem) -> Void = { _ in },
         close: @escaping () -> Void = {}, openSettings: @escaping () -> Void, fix: @escaping (Library.Note.Action) -> Void) {
        self.library = library
        self.style = style
        self.motion = motion
        self.pick = pick
        self.dragOut = dragOut
        self.close = close
        self.openSettings = openSettings
        self.fix = fix
    }

    private var isIsland: Bool { if case .island = style { return true } else { return false } }

    static let columns = 5
    static let tileWidth: CGFloat = 64
    static let width: CGFloat = 18 * 2 + CGFloat(columns) * tileWidth + CGFloat(columns - 1) * 4

    var body: some View {
        let tucked = library.tucked
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Arrangement.panelSentence(count: tucked.count))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.ink)
                Text(Arrangement.panelHint(count: tucked.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.muted)
            }
            if let note = library.note {
                HStack(spacing: 8) {
                    Text(note.text).font(.system(size: 12)).foregroundStyle(Color.seal)
                    if note.action != .none {
                        Button(tr("Allow…")) { fix(note.action) }
                            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.seal).underline()
                    }
                }
            }
            if !tucked.isEmpty { grid(tucked) }
            Hairline()
            HStack {
                QuietButton(title: tr("Settings…"), action: openSettings)
                Spacer()
                if case .ready = updater.state {
                    Button(tr("Restart to Update")) { updater.restart() }
                        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.seal)
                    Spacer()
                }
                Text(tr("⌃⌥ Space")).font(.system(size: 12)).foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, topPadding)
        .padding(.bottom, 12)
        .frame(width: Self.width)
        .background(background)
        .environment(\.colorScheme, isIsland ? .dark : colorScheme)
        // The island grows out of the notch and shrinks back into it; the popover unfolds from its arrow.
        .scaleEffect(x: motion.shown ? 1 : (isIsland ? 0.5 : 0.94), y: motion.shown ? 1 : (isIsland ? 0.08 : 0.9), anchor: .top)
        .opacity(motion.shown ? 1 : 0)
        .overlay(alignment: .top) {
            // The neck sits over the notch: clicking the notch again closes the island.
            if case .island(let notch, let bar) = style {
                Color.clear.frame(width: notch, height: bar).contentShape(Rectangle()).onTapGesture(perform: close)
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private var topPadding: CGFloat {
        switch style {
        case .popover(let arrowX): 16 + (arrowX == nil ? 0 : PopoverShape.arrowHeight)
        case .island(_, let bar): bar + 14
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .popover(let arrowX):
            PopoverShape(arrowX: arrowX).fill(Color.paper)
                .overlay(PopoverShape(arrowX: arrowX).stroke(Color.rule, lineWidth: 1))
        case .island(let notch, let bar):
            IslandShape(notchWidth: notch, barHeight: bar).fill(Color.black)
        }
    }

    @ViewBuilder
    private func grid(_ tucked: [Entry]) -> some View {
        let rows = (tucked.count + Self.columns - 1) / Self.columns
        let content = LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.tileWidth), spacing: 4), count: Self.columns),
                                alignment: .leading, spacing: 4) {
            ForEach(tucked) { entry in
                TileView(entry: entry, onClick: { button in pick(entry.item, button) }, onDragOut: { dragOut(entry.item) })
            }
        }
        if rows > 4 {
            ScrollView(.vertical, showsIndicators: false) { content }.frame(height: 4.5 * 70)
        } else {
            content
        }
    }
}

/// Drives the panel's open and close animation.
final class PanelMotion: ObservableObject {
    @Published var shown: Bool
    init(shown: Bool) { self.shown = shown }
}

/// The floating window that holds the panel.
final class PanelWindow: NSPanel {
    var onDismiss: (() -> Void)?
    private var watch: AnyCancellable?
    private let motion = PanelMotion(shown: false)
    private var closing = false

    /// Shown and not on its way out.
    var isOpen: Bool { isVisible && !closing }

    @MainActor
    func hide() {
        guard isVisible, !closing else { return }
        closing = true
        // From now on clicks go through to whatever is under it (an item being brought into view right here).
        ignoresMouseEvents = true
        withAnimation(.easeIn(duration: 0.16)) { motion.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.closing else { return }
            self.orderOut(nil)
            self.closing = false
        }
    }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }

    /// Whether the window server has the window on screen, which AppKit's `isVisible` does not always match.
    var isOnScreenNow: Bool {
        guard windowNumber > 0,
              let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(windowNumber)) as? [[String: Any]]
        else { return false }
        return info.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }
    override func cancelOperation(_ sender: Any?) { onDismiss?() }

    /// AppKit pushes a window down out of the menu bar by default. The island must sit at the very top of the
    /// screen, over the notch, so its neck covers the camera housing instead of hanging below it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Shows the panel on `screen`: an island growing out of the notch when `notch` (AppKit coordinates) is given,
    /// otherwise a popover whose arrow points at `anchorX`.
    @MainActor
    func show(library: Library, anchorX: CGFloat?, notch: CGRect?, on screen: NSScreen,
              pick: @escaping (MenuBarItem, CGMouseButton) -> Void, dragOut: @escaping (MenuBarItem) -> Void,
              close: @escaping () -> Void,
              openSettings: @escaping () -> Void, fix: @escaping (Library.Note.Action) -> Void) {
        closing = false
        ignoresMouseEvents = false
        motion.shown = false
        let margin: CGFloat = 8
        let width = PanelView.width
        appearance = notch == nil ? nil : NSAppearance(named: .darkAqua)
        let style: PanelStyle
        var x: CGFloat
        let top: CGFloat
        if let notch {
            // The menu bar can be a few points taller than the camera housing: the body starts below the menu bar.
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            style = .island(notchWidth: notch.width, barHeight: max(notch.height, menuBar))
            x = notch.midX - width / 2
            top = screen.frame.maxY
        } else {
            x = (anchorX ?? screen.frame.maxX - margin - width / 2) - width / 2
            x = min(max(x, screen.frame.minX + margin), screen.frame.maxX - margin - width)
            style = .popover(arrowX: anchorX.map { $0 - x })
            let menuBarHeight = max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top, 24)
            top = screen.frame.maxY - menuBarHeight + 2
        }
        x = min(max(x, screen.frame.minX + margin), screen.frame.maxX - margin - width)
        let view = NSHostingView(rootView: PanelView(library: library, style: style, motion: motion, pick: pick, dragOut: dragOut, close: close,
                                                 openSettings: openSettings, fix: fix))
        let size = view.fittingSize
        contentView = view
        setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
        NSLog("Spill: panel at %@ on a screen %@", NSStringFromRect(frame), NSStringFromRect(screen.frame))
        // A fresh read can add or drop tiles: keep the top edge where it is and follow the new height.
        watch = library.objectWillChange.receive(on: RunLoop.main).sink { [weak self, weak view] _ in
            DispatchQueue.main.async {
                guard let self, let view, self.isVisible else { return }
                let h = view.fittingSize.height
                guard abs(h - self.frame.height) > 0.5 else { return }
                self.setFrame(NSRect(x: self.frame.minX, y: self.frame.maxY - h, width: self.frame.width, height: h), display: true, animate: true)
            }
        }
        invalidateShadow()
        alphaValue = 1
        orderFrontRegardless()
        makeKey()
        DispatchQueue.main.async { [motion] in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { motion.shown = true }
        }
    }
}
