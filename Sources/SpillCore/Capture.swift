import AppKit
import CoreGraphics

/// Pictures of status item windows, including ones that are off-screen or under the notch.
///
/// `CGWindowListCreateImageFromArray` reads a window's own backing store, so it works for windows
/// nobody can see. It is marked obsoleted in the macOS 15 SDK but still exported, so it is looked up
/// at run time; SkyLight's twin is the fallback (Thaw found ScreenCaptureKit returns transparent
/// images for these windows on macOS 15, thaw-app/Thaw#1704). Needs Screen Recording.
public enum Capture {
    private typealias CreateImageFn = @convention(c) (CGRect, CFArray, CGWindowImageOption) -> Unmanaged<CGImage>?

    private static let createImage: CreateImageFn? = {
        let candidates: [(String, String)] = [
            ("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", "CGWindowListCreateImageFromArray"),
            ("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLWindowListCreateImageFromArray"),
        ]
        for (path, symbol) in candidates {
            if let h = dlopen(path, RTLD_NOW), let sym = dlsym(h, symbol) {
                return unsafeBitCast(sym, to: CreateImageFn.self)
            }
        }
        return nil
    }()

    public static func image(windowID: CGWindowID) -> CGImage? {
        guard let fn = createImage else { return nil }
        let ptr = UnsafeMutablePointer<UnsafeRawPointer?>.allocate(capacity: 1)
        defer { ptr.deallocate() }
        ptr[0] = UnsafeRawPointer(bitPattern: UInt(windowID))
        guard let array = CFArrayCreate(kCFAllocatorDefault, ptr, 1, nil) else { return nil }
        guard let image = fn(.null, array, [.boundsIgnoreFraming, .bestResolution])?.takeRetainedValue() else { return nil }
        return isFullyTransparent(image) ? nil : image
    }

    /// A picture of the item. On macOS 27 it is cut out of the bar's window, so only an item in view has one.
    public static func image(of item: MenuBarItem) -> CGImage? {
        guard SharedBar.isUsed else { return image(windowID: item.windowID) }
        guard item.isOnScreen, let bar = SharedBar.barWindow(for: item.frame), let whole = image(windowID: bar.windowID) else { return nil }
        let scale = CGFloat(whole.width) / bar.frame.width
        let part = CGRect(x: (item.frame.minX - bar.frame.minX) * scale, y: 0, width: item.frame.width * scale, height: CGFloat(whole.height))
        guard let piece = whole.cropping(to: part.integral), let image = withoutBackground(piece) else { return nil }
        return isFullyTransparent(image) ? nil : image
    }

    /// The bar's window is opaque where the bar is, so a piece cut out of it is a filled rectangle. This takes the
    /// bar's own colour, read from the piece's top and bottom edge, out again and leaves the drawing.
    static func withoutBackground(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 2, h > 2 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        return px.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            Geometry.removeBackground(raw.bindMemory(to: UInt8.self), width: w, height: h)
            return ctx.makeImage()
        }
    }

    /// RGBA8 premultiplied pixels of an image (downsampled to at most 64 pt wide for speed).
    public static func pixels(_ image: CGImage) -> [UInt8] {
        let w = min(image.width, 64), h = max(1, image.height * w / max(image.width, 1))
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? buf : []
    }

    public static func isFullyTransparent(_ image: CGImage) -> Bool {
        Geometry.meanOpaqueLuminance(rgba: pixels(image)) == nil
    }

    public static func isMonochrome(_ image: CGImage) -> Bool { Geometry.isMonochrome(rgba: pixels(image)) }

    /// Whether the captured icons are mostly light (drawn for a dark menu bar).
    public static func iconsAreLight(_ images: [CGImage]) -> Bool? {
        let values = images.compactMap { Geometry.meanOpaqueLuminance(rgba: pixels($0)) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count) > 0.5
    }
}
