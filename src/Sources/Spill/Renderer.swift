import AppKit
import SpillCore
import SwiftUI

/// Draws the panel and the settings window to PNG without showing anything on screen
/// (for the README, for checking the design, for agents). The real views go into an off-screen window.
@MainActor
enum Renderer {
    static func panel(library: Library, dark: Bool?, island: Bool = false, to url: URL) throws {
        let scheme = island ? true : (dark ?? false)
        let style: PanelStyle = island ? .island(notchWidth: 200, barHeight: 32) : .popover(arrowX: PanelView.width - 60)
        let view = PanelView(library: library, style: style, pick: { _, _ in }, openSettings: {}, fix: { _ in })
        try write(view, size: nil, dark: scheme, padding: 24, to: url)
    }

    /// The drop zone, fully open: under the icon (`island` false) or out of the notch.
    static func mouth(island: Bool, swallowed: Bool, to url: URL) throws {
        let state = MouthState()
        state.open = true
        state.swallowed = swallowed
        try write(MouthView(state: state, notch: island ? (200, 32) : nil), size: nil, dark: island, padding: 24, to: url)
    }

    static func settings(library: Library, page: SettingsPage, dark: Bool?, height: CGFloat = 580, to url: URL) throws {
        let view = SettingsView(library: library, actions: SettingsActions(change: { _, _ in }, allowAccessibility: {}, allowScreenRecording: {}), page: page)
        try write(view, size: CGSize(width: 760, height: height), dark: dark ?? false, padding: 0, to: url)
    }

    static func install(failed: Bool, dark: Bool?, to url: URL) throws {
        let model = InstallModel(failed ? .failed(tr("This download is not complete. Download Spill again.")) : .installing)
        try write(InstallView(model: model), size: nil, dark: dark ?? false, padding: 0, to: url)
    }

    static func whatsNew(dark: Bool?, to url: URL) throws {
        try write(WhatsNewView(entries: WhatsNewStore.latest) {}, size: nil, dark: dark ?? false, padding: 0, to: url)
    }

    static func welcome(_ model: WelcomeModel, clicks: [(CGPoint, CGPoint)], dark: Bool?, to url: URL) throws {
        try write(WelcomeView(model: model), size: WelcomeView.size, dark: dark ?? false, padding: 0, clicks: clicks, to: url)
    }

    private static func write<V: View>(_ view: V, size fixed: CGSize?, dark: Bool, padding: CGFloat, clicks: [(CGPoint, CGPoint)] = [], to url: URL) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.padding(padding))
        host.appearance = appearance
        let size = fixed ?? host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        // Let SwiftUI finish its passes (scroll views, lazy grids) before the picture is taken.
        for _ in 0..<4 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            host.layoutSubtreeIfNeeded()
        }
        if !clicks.isEmpty {
            // Presses only reach a window that is on screen: far outside every display, and never in front.
            NSApplication.shared.setActivationPolicy(.prohibited)
            window.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
            window.orderBack(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        }
        for (from, to) in clicks {
            var path: [(NSEvent.EventType, CGPoint)] = [(.leftMouseDown, from)]
            if from != to {
                for i in 1...8 {
                    let part = CGFloat(i) / 8
                    path.append((.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)))
                }
            }
            path.append((.leftMouseUp, to))
            for (type, p) in path {
                if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: p.x, y: size.height - p.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(e) }
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
