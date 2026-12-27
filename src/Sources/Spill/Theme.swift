import AppKit
import SwiftUI

/// The design zen: warm paper, ink, hairlines, one terracotta accent used like a seal.
/// Light by default; dark follows the system.
enum Palette {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    static let paper = dynamic(0xF7F5F1, 0x161513)
    static let sidebar = dynamic(0xEFECE6, 0x1D1B19)
    static let ink = dynamic(0x1F1D1A, 0xECE8E1)
    static let muted = dynamic(0x77716A, 0x9C958C)
    static let rule = dynamic(0xE2DDD5, 0x2E2C28)
    static let accent = dynamic(0xC2562F, 0xE07A55)
}

extension Color {
    static let paper = Color(nsColor: Palette.paper)
    static let sidebar = Color(nsColor: Palette.sidebar)
    static let ink = Color(nsColor: Palette.ink)
    static let muted = Color(nsColor: Palette.muted)
    static let rule = Color(nsColor: Palette.rule)
    static let seal = Color(nsColor: Palette.accent)
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Color.rule).frame(height: 1) }
}

/// A quiet text button: muted, no chrome, ink on hover.
struct QuietButton: View {
    var title: String
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12)).foregroundStyle(hover ? Color.ink : Color.muted)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
