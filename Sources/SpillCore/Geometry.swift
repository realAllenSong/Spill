import CoreGraphics
import Foundation

/// Pure geometry: which windows are status items, where they are, and where to put one so it can be seen.
/// Kept free of system calls so it can be unit-tested against recorded window lists.
public enum Geometry {
    /// `kCGStatusWindowLevel`.
    public static let statusLayer = 25

    /// True for a window that is a menu bar extra rather than a divider, a spacer or a hidden placeholder.
    public static func isStatusItem(_ w: WindowRecord, ownPID: pid_t? = nil) -> Bool {
        guard w.layer == statusLayer else { return false }
        if let ownPID, w.pid == ownPID { return false }
        // Real items are menu-bar tall and icon-wide. Bar managers park 5000 pt dividers and
        // 0-1 pt markers at this level; skip those.
        guard w.frame.height >= 16, w.frame.height <= 60 else { return false }
        guard w.frame.width >= 6, w.frame.width <= 600 else { return false }
        return true
    }

    /// Makes the bar behind an icon transparent (RGBA8 premultiplied, in place). Each column's background is the mix of
    /// its top and bottom pixel, since a wallpaper shows through the bar. How far a pixel is from it, measured against
    /// the strongest pixel, becomes its opacity; the colour is what must have been drawn to give that mix.
    static func removeBackground(_ px: UnsafeMutableBufferPointer<UInt8>, width w: Int, height h: Int) {
        func at(_ x: Int, _ y: Int, _ c: Int) -> Double { Double(px[(y * w + x) * 4 + c]) }
        // An image that is already see-through at its edges has no background to take out.
        guard (0..<w).allSatisfy({ at($0, 0, 3) > 250 && at($0, h - 1, 3) > 250 }) else { return }
        var distance = [Double](repeating: 0, count: w * h), back = [Double](repeating: 0, count: w * h * 3), strongest = 0.0
        for y in 0..<h {
            let down = Double(y) / Double(h - 1)
            for x in 0..<w {
                var d = 0.0
                for c in 0..<3 {
                    let b = at(x, 0, c) * (1 - down) + at(x, h - 1, c) * down
                    back[(y * w + x) * 3 + c] = b
                    d = max(d, abs(at(x, y, c) - b))
                }
                distance[y * w + x] = d
                strongest = max(strongest, d)
            }
        }
        for i in 0..<(w * h) {
            // Fainter than this is the bar's own shading, and a piece with nothing stronger holds no icon.
            let alpha = strongest < 24 || distance[i] < 6 ? 0 : min(1, distance[i] / strongest)
            for c in 0..<3 {
                let drawn = alpha == 0 ? 0 : min(255, max(0, (Double(px[i * 4 + c]) - back[i * 3 + c] * (1 - alpha)) / alpha))
                px[i * 4 + c] = UInt8(drawn * alpha)
            }
            px[i * 4 + 3] = UInt8(alpha * 255)
        }
    }

    /// The status window at `frame`. On macOS 26 an app's own item is a window of Control Center's, known only by its place.
    public static func hostedWindow(at frame: CGRect, in row: [WindowRecord]) -> CGWindowID? {
        row.filter { abs($0.frame.minX - frame.minX) < 2 && abs($0.frame.width - frame.width) < 2 && abs($0.frame.minY - frame.minY) < 4 }
            .min { abs($0.frame.minX - frame.minX) < abs($1.frame.minX - frame.minX) }?.windowID
    }

    /// Drops status windows that are kept but not drawn on top of drawn ones: macOS's recording indicator keeps
    /// its window in the row while it is off, overlapping the items there. It is no place to move anything to.
    public static func withoutGhosts(_ records: [WindowRecord]) -> [WindowRecord] {
        let drawn = records.filter(\.isOnScreen)
        return records.filter { r in
            r.isOnScreen || !drawn.contains { horizontalOverlap($0.frame, r.frame) > 4 && abs($0.frame.minY - r.frame.minY) < 2 }
        }
    }

    /// The display whose menu bar holds the status items (the one with most of them in view).
    public static func menuBarDisplay(items: [MenuBarItem], displays: [DisplayGeometry]) -> DisplayGeometry? {
        let visible = items.filter { $0.state == .visible }
        guard !visible.isEmpty else { return displays.first }
        return displays.max { a, b in
            visible.filter { display(for: $0.frame, in: [a]) != nil }.count <
                visible.filter { display(for: $0.frame, in: [b]) != nil }.count
        }
    }

    /// Whether a press at `p` is a click on the notch. A Command-press picks a menu bar item up (macOS keeps items under
    /// the notch too, and on macOS 27 Spill's own drags are real ones), so it never counts.
    public static func isClick(at p: CGPoint, onNotch notch: CGRect, command: Bool) -> Bool {
        !command && notch.insetBy(dx: -2, dy: -2).contains(p)
    }

    /// The display whose menu bar row the frame sits in, if any.
    public static func display(for frame: CGRect, in displays: [DisplayGeometry]) -> DisplayGeometry? {
        displays.first { d in
            abs(frame.minY - d.frame.minY) < 2 && frame.maxX > d.frame.minX && frame.minX < d.frame.maxX
        }
    }

    /// How a status item at `frame` looks to the user.
    public static func state(frame: CGRect, isOnScreen: Bool, displays: [DisplayGeometry]) -> ItemState {
        if let d = display(for: frame, in: displays) {
            if let notch = d.notch, horizontalOverlap(frame, notch) > 0.5 {
                return .behindNotch
            }
            // Drawn and mostly on the screen (the clock's window pokes a couple of points past the edge).
            if isOnScreen, horizontalOverlap(frame, d.frame) >= frame.width * 0.75 {
                return .visible
            }
        }
        return .hidden
    }

    public static func horizontalOverlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX))
    }

    /// macOS does not draw a status item that starts within about this many points right of the notch: measured on
    /// a 16" MacBook Pro (1496 pt wide), an item at notch + 17 pt stays undrawn (window off screen) while one at notch + 35 pt shows.
    public static let notchDeadZone: CGFloat = 35

    /// Left edge of the free stretch of menu bar on the display: right of the notch's dead zone, or right of the
    /// app menus on a display without one.
    public static func leftLimit(on display: DisplayGeometry, appMenuMaxX: CGFloat?) -> CGFloat {
        var limit = display.frame.minX + 4
        if let notch = display.notch { limit = max(limit, notch.maxX + notchDeadZone) }
        if let appMenuMaxX { limit = max(limit, appMenuMaxX + 4) }
        return limit
    }

    /// Picks the visible item to drop `width` points of item just left of, so that the dropped item lands
    /// fully in view. Items left of the target slide further left (behind the notch) until it is put back.
    ///
    /// Status items are anchored to the right edge, so inserting left of `T` places the new item at
    /// `T.minX - width`. The leftmost `T` for which that is still right of `limit` disturbs the fewest items.
    public static func insertionTarget(forWidth width: CGFloat, items: [MenuBarItem], on display: DisplayGeometry,
                                       limit: CGFloat, excluding windowID: CGWindowID? = nil) -> MenuBarItem? {
        let candidates = items
            .filter { $0.state == .visible && $0.windowID != windowID && !$0.isImmovable }
            .filter { Geometry.display(for: $0.frame, in: [display]) != nil }
            .sorted { $0.frame.minX < $1.frame.minX }
        return candidates.first { $0.frame.minX - width >= limit }
    }

    /// Where to put an item back after showing it: left of the item that was on its right before,
    /// or right of the one on its left when it was last in the row.
    public enum ReturnDestination: Equatable, Sendable {
        case leftOf(CGWindowID)
        case rightOf(CGWindowID)
    }

    public static func returnDestination(for item: MenuBarItem, in items: [MenuBarItem]) -> ReturnDestination? {
        let ordered = items.sorted { ($0.frame.minX, $0.windowID) < ($1.frame.minX, $1.windowID) }
        guard let i = ordered.firstIndex(where: { $0.windowID == item.windowID }) else { return nil }
        if let right = ordered[(i + 1)...].first(where: { $0.frame.minX > item.frame.minX }) {
            return .leftOf(right.windowID)
        }
        if i > 0 { return .rightOf(ordered[i - 1].windowID) }
        return nil
    }

    /// Items in menu bar order, the ones the user cannot reach first.
    public static func panelOrder(_ items: [MenuBarItem]) -> (hidden: [MenuBarItem], visible: [MenuBarItem]) {
        let ordered = items.sorted { ($0.frame.minX, $0.windowID) < ($1.frame.minX, $1.windowID) }
        return (ordered.filter { !$0.state.isReachable }, ordered.filter { $0.state.isReachable })
    }

    /// Converts an AppKit screen rect (origin bottom-left of the primary display) to CoreGraphics global
    /// coordinates (origin top-left of the primary display).
    public static func cgRect(fromAppKit r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// The notch, in AppKit coordinates, from the two unobscured top areas AppKit reports. They are global on some systems and
    /// screen-local on others, so both readings are accepted.
    public static func notchRect(screenFrame: CGRect, topLeft: CGRect?, topRight: CGRect?, safeTop: CGFloat) -> CGRect? {
        guard let l = topLeft, let r = topRight, safeTop > 0 else { return nil }
        let isGlobal = l.minX >= screenFrame.minX - 0.5 && r.maxX <= screenFrame.maxX + 0.5
        let dx = isGlobal ? 0 : screenFrame.minX
        let minX = l.maxX + dx
        let maxX = r.minX + dx
        guard maxX > minX else { return nil }
        return CGRect(x: minX, y: screenFrame.maxY - safeTop, width: maxX - minX, height: safeTop)
    }

    /// True when the opaque pixels of an RGBA8 premultiplied buffer are (nearly) grey. Such an icon is a
    /// silhouette and can be drawn in any colour, so it stays readable on light and dark paper alike.
    public static func isMonochrome(rgba: [UInt8]) -> Bool {
        var opaque = 0, coloured = 0
        var i = 0
        while i + 3 < rgba.count {
            let a = Double(rgba[i + 3]) / 255
            if a > 0.3 {
                opaque += 1
                let r = Double(rgba[i]) / 255 / a, g = Double(rgba[i + 1]) / 255 / a, b = Double(rgba[i + 2]) / 255 / a
                if max(r, g, b) - min(r, g, b) > 0.2 { coloured += 1 }
            }
            i += 4
        }
        return opaque > 0 && Double(coloured) / Double(opaque) < 0.04
    }

    /// Mean luminance (0...1) of the opaque pixels of an RGBA8 premultiplied buffer, or nil if fully transparent.
    /// Used to choose a panel appearance on which captured icons stay readable.
    public static func meanOpaqueLuminance(rgba: [UInt8]) -> Double? {
        var sum = 0.0
        var weight = 0.0
        var i = 0
        while i + 3 < rgba.count {
            let a = Double(rgba[i + 3]) / 255
            if a > 0.2 {
                let r = Double(rgba[i]) / 255 / a, g = Double(rgba[i + 1]) / 255 / a, b = Double(rgba[i + 2]) / 255 / a
                sum += (0.2126 * r + 0.7152 * g + 0.0722 * b) * a
                weight += a
            }
            i += 4
        }
        return weight > 0 ? sum / weight : nil
    }
}
