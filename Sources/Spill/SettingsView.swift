import AppKit
import ServiceManagement
import SpillCore
import SwiftUI

struct SettingsActions {
    var change: (Entry, Placement) -> Void
    var allowAccessibility: () -> Void
    var allowScreenRecording: () -> Void
    var showWelcome: () -> Void = {}
    var showWhatsNew: () -> Void = {}
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case items = "Items", general = "General", about = "About"
    var id: String { rawValue }
    var title: String { tr(rawValue) }
}

/// Sidebar plus plain pages: typography and hairlines, no boxes.
struct SettingsView: View {
    @ObservedObject var library: Library
    var actions: SettingsActions
    @State var page: SettingsPage = .items
    @ObservedObject private var language = Language.shared

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color.rule).frame(width: 1)
            ScrollView {
                Group {
                    switch page {
                    case .items: ItemsPage(library: library, actions: actions)
                    case .general: GeneralPage(library: library, actions: actions)
                    case .about: AboutPage(actions: actions)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 44)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.paper)
        }
        .id(language.chinese)
        .frame(minWidth: 700, minHeight: 520)
        .background(Color.paper)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsPage.allCases) { p in
                Button { page = p } label: {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5).fill(page == p ? Color.seal : .clear).frame(width: 3, height: 16)
                        Text(p.title).font(.system(size: 13)).foregroundStyle(Color.ink)
                        Spacer()
                    }
                    .padding(.vertical, 6).padding(.trailing, 10)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(page == p ? Color.ink.opacity(0.06) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.top, 52)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .frame(width: 176)
        .background(Color.sidebar)
    }
}

// MARK: - Items

struct ItemsPage: View {
    @ObservedObject var library: Library
    var actions: SettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Items")).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.ink)
            Text(Arrangement.summary(library.counts))
                .font(.system(size: 13)).foregroundStyle(Color.ink).padding(.top, 8)
            Text(tr("Put the ones you rarely use in Spill. Hide the ones you never want to see. On an external display Spill stands aside and its items stay in the menu bar."))
                .font(.system(size: 12)).foregroundStyle(Color.muted).padding(.top, 3)
            if let note = library.note {
                HStack(spacing: 8) {
                    Text(note.text).font(.system(size: 12)).foregroundStyle(Color.seal)
                    if note.action != .none {
                        Button(tr("Allow…")) {
                            note.action == .accessibility ? actions.allowAccessibility() : actions.allowScreenRecording()
                        }
                        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.seal).underline()
                    }
                }
                .padding(.top, 10)
            }
            group(tr("In the menu bar"), .menuBar, empty: nil)
            group(tr("In Spill"), .spill, empty: tr("Nothing yet. Choose Spill on an item above to tuck it away."))
            group(tr("Hidden"), .hidden, empty: nil)
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ placement: Placement, empty: String?) -> some View {
        let rows = library.group(placement)
        if !rows.isEmpty || empty != nil {
            VStack(alignment: .leading, spacing: 0) {
                Text(Lang.chinese ? title : title.uppercased())
                    .font(.system(size: 11, weight: .medium)).tracking(0.8).foregroundStyle(Color.muted)
                    .padding(.top, 26).padding(.bottom, 8)
                Hairline()
                if rows.isEmpty, let empty {
                    Text(empty).font(.system(size: 12)).foregroundStyle(Color.muted).padding(.vertical, 12)
                    Hairline()
                }
                ForEach(rows) { entry in
                    ItemRow(entry: entry, placement: placement, busy: library.moving.contains(entry.id)) { actions.change(entry, $0) }
                    Hairline()
                }
            }
        }
    }
}

struct ItemRow: View {
    var entry: Entry
    var placement: Placement
    var busy: Bool
    var onChange: (Placement) -> Void

    private var detail: String {
        switch entry.item.state {
        case .visible: return entry.item.app == entry.item.shortName ? "" : entry.item.app
        case .behindNotch: return tr("Behind the notch")
        case .hidden: return tr("Out of sight")
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ItemImage(entry: entry, maxWidth: 30, maxHeight: 18).frame(width: 40, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.item.shortName).font(.system(size: 13)).foregroundStyle(Color.ink).lineLimit(1)
                if !detail.isEmpty { Text(detail).font(.system(size: 11)).foregroundStyle(Color.muted).lineLimit(1) }
            }
            Spacer(minLength: 12)
            if entry.item.isImmovable {
                Text(tr("macOS keeps this one in the menu bar")).font(.system(size: 12)).foregroundStyle(Color.muted)
            } else {
                if busy { ProgressView().controlSize(.small) }
                Picker("", selection: Binding(get: { placement }, set: onChange)) {
                    Text(tr("Menu bar")).tag(Placement.menuBar)
                    Text(verbatim: "Spill").tag(Placement.spill)
                    Text(tr("Hidden")).tag(Placement.hidden)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 240).disabled(busy)
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - General

struct CardRow<Trailing: View>: View {
    var title: String
    var detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.ink)
                    Text(detail).font(.system(size: 12)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                trailing
            }
            .padding(.vertical, 14)
            Hairline()
        }
    }
}

struct GeneralPage: View {
    @ObservedObject var library: Library
    var actions: SettingsActions
    @ObservedObject private var language = Language.shared
    @ObservedObject private var updater = Updater.shared
    @AppStorage("clickNotch") private var clickNotch = true
    @AppStorage(Updater.automaticKey) private var autoUpdate = true
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("General")).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.ink)
            Text(tr("Spill opens from its icon, from the notch, or with ⌃⌥ Space."))
                .font(.system(size: 13)).foregroundStyle(Color.ink).padding(.top, 8).padding(.bottom, 18)
            Hairline()
            CardRow(title: tr("Click the notch"), detail: tr("Clicking the camera housing opens Spill.")) {
                Toggle("", isOn: $clickNotch).toggleStyle(.switch).labelsHidden()
            }
            CardRow(title: tr("Open at login"), detail: loginError ?? tr("Start Spill when you log in.")) {
                Toggle("", isOn: Binding(get: { atLogin }, set: setLogin)).toggleStyle(.switch).labelsHidden()
            }
            CardRow(title: tr("Language"), detail: tr("For Spill alone. The Mac's own language stays as it is.")) {
                Picker(tr("Language"), selection: Binding(get: { language.choice }, set: language.choose)) {
                    Text(tr("Same as the Mac")).tag(Language.Choice.system)
                    Text(verbatim: "English").tag(Language.Choice.english)
                    Text(verbatim: "简体中文").tag(Language.Choice.chinese)
                }
                .labelsHidden().fixedSize()
            }
            CardRow(title: tr("Update automatically"), detail: tr("The only thing Spill uses the network for. Nothing about you or your Mac is sent.")) {
                Toggle(tr("Update automatically"), isOn: $autoUpdate).toggleStyle(.switch).labelsHidden()
                    .onChange(of: autoUpdate) { _, on in if on { Task { await updater.check() } } }
            }
            CardRow(title: tr("Accessibility"),
                    detail: library.permissions.accessibility ? tr("Allowed. Spill can move items and open their menus.")
                                                              : tr("Needed to move items and open their menus.")) {
                if !library.permissions.accessibility { Button(tr("Open System Settings…"), action: actions.allowAccessibility) }
            }
            CardRow(title: tr("Screen Recording"),
                    detail: library.permissions.screenRecording ? tr("Allowed. Spill shows the real icons.")
                                                                : tr("Optional. Without it Spill shows app icons instead of the real ones.")) {
                if !library.permissions.screenRecording { Button(tr("Open System Settings…"), action: actions.allowScreenRecording) }
            }
            if let other = library.otherManagers.first {
                CardRow(title: trRunning(other), detail: tr("Quit it before using Spill. Both move menu bar items, and they fight over positions.")) {}
            }
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = tr("Could not change this. Move Spill to Applications first.")
        }
        atLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - About

struct AboutPage: View {
    var actions: SettingsActions
    @ObservedObject private var updater = Updater.shared

    /// What is true about updates now, and the one thing to do about it.
    @ViewBuilder private var update: some View {
        HStack(spacing: 12) {
            Text(trVersion(Updater.version) + (status.isEmpty ? "" : "  ·  " + status)).foregroundStyle(Color.muted)
            switch updater.state {
            case .ready: action(tr("Restart to Update")) { updater.restart() }
            case .manual: action(tr("Download")) { NSWorkspace.shared.open(Updates.releasesPage) }
            case .idle, .upToDate, .offline, .failed: action(tr("Check for Updates")) { Task { await updater.check() } }
            case .checking, .downloading, .installing: ProgressView().controlSize(.mini)
            }
        }
        .font(.system(size: 12))
    }

    private var status: String {
        switch updater.state {
        case .idle: ""
        case .checking: tr("Checking…")
        case .upToDate: tr("Up to date")
        case .downloading(let v): trDownloading(v)
        case .ready(let v): trReady(v)
        case .installing: tr("Updating…")
        case .manual(let v): trAvailable(v)
        case .offline: tr("Could not reach the update server")
        case .failed(let why): why
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: Art.icon).resizable().frame(width: 96, height: 96)
            Text(verbatim: "Spill").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.ink).padding(.top, 14)
            update.padding(.top, 4)
            Text(tr("Every menu bar item on a notched Mac, one click away."))
                .font(.system(size: 13)).foregroundStyle(Color.ink).padding(.top, 14)
            Text(tr("Spill follows the item-moving approach of Ice and Thaw, both GPL-3.0, and is GPL-3.0 too."))
                .font(.system(size: 12)).foregroundStyle(Color.muted).padding(.top, 4)
            HStack(spacing: 16) {
                action(tr("What's New"), actions.showWhatsNew)
                action(tr("Welcome Guide"), actions.showWelcome)
                link("GitHub", "https://github.com/realAllenSong/Spill")
                link(tr("Report an issue"), "https://github.com/realAllenSong/Spill/issues")
            }
            .padding(.top, 18)
            Text(verbatim: "© realAllenSong").font(.system(size: 12)).foregroundStyle(Color.muted).padding(.top, 28)
        }
    }

    private func link(_ title: String, _ url: String) -> some View {
        action(title) { NSWorkspace.shared.open(URL(string: url)!) }
    }

    private func action(_ title: String, _ act: @escaping () -> Void) -> some View {
        Button(title, action: act)
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.seal).underline()
    }
}

/// The settings window.
final class SettingsWindow: NSWindow {
    init(library: Library, actions: SettingsActions) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 760, height: 580),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Spill"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isReleasedWhenClosed = false
        backgroundColor = Palette.paper
        contentView = NSHostingView(rootView: SettingsView(library: library, actions: actions))
        setFrameAutosaveName("SpillSettings")
        center()
    }
}
