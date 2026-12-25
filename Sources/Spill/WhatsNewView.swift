import AppKit
import SpillCore
import SwiftUI

@MainActor
enum WhatsNewStore {
    static let seenKey = "whatsNewSeen"

    static let bundled: [WhatsNew.Entry] = Bundle.main.url(forResource: "WhatsNew", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([WhatsNew.Entry].self, from: $0) } ?? []

    /// Once per launch. Remembered as seen at once: it is shown one time, also if Spill quits with it open.
    static func due(usedBefore: Bool) -> [WhatsNew.Entry] {
        let defaults = UserDefaults.standard
        let d = WhatsNew.decide(lastSeen: defaults.string(forKey: seenKey), current: Updater.version, usedBefore: usedBefore, entries: bundled)
        defaults.set(d.record, forKey: seenKey)
        return d.entries
    }

    /// For Settings: this version's, or the latest one that has any.
    static var latest: [WhatsNew.Entry] { Array(bundled.filter { !Updates.isNewer($0.version, than: Updater.version) }.prefix(1)) }
}

struct WhatsNewView: View {
    var entries: [WhatsNew.Entry]
    var done: () -> Void
    @ObservedObject private var language = Language.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(trWhatsNew(entries.first?.version ?? Updater.version))
                .font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(WhatsNew.lines(entries, chinese: language.chinese), id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(Color.seal).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                        Text(line).font(.system(size: 14)).foregroundStyle(Color.ink).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.top, 18)
            HStack {
                QuietButton(title: tr("All changes")) {
                    NSWorkspace.shared.open(URL(string: "https://github.com/realAllenSong/Spill/blob/main/CHANGELOG\(language.chinese ? ".zh" : "").md")!)
                }
                Spacer()
                SealButton(title: tr("OK"), action: done)
            }
            .padding(.top, 26)
        }
        .padding(.horizontal, 30).padding(.top, 44).padding(.bottom, 24)
        .frame(width: 440, alignment: .leading)
        .background(Color.paper)
    }
}

/// The one button that matters on a screen.
struct SealButton: View {
    var title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
                .padding(.horizontal, 20).frame(minWidth: 84, minHeight: 32)
                .background(Capsule().fill(Color.seal)).contentShape(Capsule())
        }
        .buttonStyle(.plain).keyboardShortcut(.defaultAction)
    }
}

/// A plain paper window with only a close button, for the guide, What's New and the installer.
final class PaperWindow: NSWindow {
    var onClose: (() -> Void)?

    init<V: View>(_ view: V, title: String) {
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        self.title = title
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        isReleasedWhenClosed = false
        backgroundColor = Palette.paper
        let host = NSHostingView(rootView: view.ignoresSafeArea())
        host.safeAreaRegions = []
        contentView = host
        setContentSize(host.fittingSize)
        center()
    }

    override func close() {
        super.close()
        let f = onClose
        onClose = nil
        f?()
    }
}
