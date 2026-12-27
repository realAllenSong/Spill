import ApplicationServices
import ServiceManagement
import SpillCore
import SwiftUI

/// The guide a new user sees once, and can open again from Settings: a language, then the three things Spill does, tried by
/// hand on a sample menu bar, then the permissions and a few settings. Nothing is asked for to get through it.
@MainActor
final class WelcomeModel: ObservableObject {
    @Published var flow: WelcomeFlow
    /// How far the sample icon has been dragged.
    @Published var drag = CGSize.zero
    @Published var accessibility = AXIsProcessTrusted()
    @Published var screenRecording = CGPreflightScreenCaptureAccess()
    @Published var atLogin: Bool
    /// Opened again from Settings: nothing is changed by finishing.
    let again: Bool
    var finish: () -> Void = {}
    var allowAccessibility: () -> Void = {}
    var allowScreenRecording: () -> Void = {}

    init(step: WelcomeFlow.Step = .language, again: Bool = false) {
        flow = WelcomeFlow(step)
        self.again = again
        atLogin = again ? SMAppService.mainApp.status == .enabled : true
    }

    func go(_ change: (inout WelcomeFlow) -> Void) {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(still ? nil : .spring(response: 0.42, dampingFraction: 0.82)) {
            drag = .zero
            change(&flow)
        }
    }

    func forward() {
        var more = true
        go { more = $0.forward() }
        if !more { end() }
    }

    /// Finished, skipped or closed. Open at login changes only if its switch was seen.
    func end() {
        if flow.page == .settings {
            do {
                if atLogin, SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
                if !atLogin, SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            } catch { NSLog("Spill: open at login: %@", error.localizedDescription) }
        }
        finish()
    }
}

struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    @ObservedObject private var language = Language.shared
    static let size = CGSize(width: 720, height: 540)

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.flow.page {
                case .language: languagePage
                case .tryIt: tryPage
                case .permissions: permissionsPage
                case .settings: settingsPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            if model.flow.page != .language { footer }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.paper)
        .accessibilityAddTraits(.isModal)
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 18) {
                QuietButton(title: tr("Back")) { model.go { $0.back() } }
                if model.flow.page != .settings { QuietButton(title: tr("Skip")) { model.end() } }
            }
            .frame(width: 180, alignment: .leading)
            Spacer()
            HStack(spacing: 7) {
                ForEach(WelcomeFlow.Page.allCases, id: \.self) { p in
                    Capsule().fill(p == model.flow.page ? Color.seal : Color.ink.opacity(0.14)).frame(width: p == model.flow.page ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement().accessibilityLabel(trStep(model.flow.page.rawValue + 1, WelcomeFlow.Page.allCases.count))
            Spacer()
            SealButton(title: model.flow.page == .settings ? tr("Start Using Spill") : tr("Continue")) { model.forward() }
                .frame(width: 180, alignment: .trailing)
        }
        .padding(.horizontal, 32).padding(.bottom, 26).padding(.top, 10)
    }

    private func head(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 24, weight: .semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 14)).foregroundStyle(Color.muted).lineSpacing(3)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 560)
    }

    // MARK: Language

    private var languagePage: some View {
        VStack(spacing: 0) {
            Image(nsImage: Art.icon).resizable().frame(width: 112, height: 112).accessibilityHidden(true)
            Text(verbatim: "Spill").font(.system(size: 28, weight: .semibold)).foregroundStyle(Color.ink).padding(.top, 14)
            Text(verbatim: Language.systemIsChinese ? "选择语言  ·  Choose your language" : "Choose your language  ·  选择语言")
                .font(.system(size: 14)).foregroundStyle(Color.muted).padding(.top, 6)
            HStack(spacing: 12) {
                // The Mac's own language first, and on Return.
                ForEach(Language.systemIsChinese ? [true, false] : [false, true], id: \.self) { chinese in
                    let preferred = chinese == language.chinese
                    Button { language.speak(chinese: chinese); model.forward() } label: {
                        Text(verbatim: chinese ? "简体中文" : "English").font(.system(size: 15, weight: .medium))
                            .foregroundStyle(preferred ? Color.paper : Color.ink).frame(width: 168, height: 44)
                            .background(Capsule().fill(preferred ? Color.seal : Color.ink.opacity(0.06))).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).keyboardShortcut(preferred ? .defaultAction : nil)
                }
            }
            .padding(.top, 34)
        }
    }

    // MARK: Trying it

    private var tryPage: some View {
        VStack(spacing: 0) {
            SampleBar(model: model).frame(height: 300)
            head(sentence.0, sentence.1).padding(.top, 26)
            Spacer(minLength: 0)
        }
    }

    private var sentence: (String, String) {
        switch model.flow.step {
        case .drag: (tr("Hold ⌘ and drag an icon onto the notch"), tr("That is how you tuck away the ones you rarely use. Try it with the glowing one."))
        case .open: (tr("Now click the notch"), tr("What you tucked away is in there, with everything the notch was covering."))
        default: model.flow.done
            ? (tr("That is all there is to it"), tr("Its menu opens where it always does. When you close it, the icon goes back behind the notch."))
            : (tr("Click an icon to open it"), tr("The panel lists only what is out of sight. ⌃⌥ Space opens it too."))
        }
    }

    // MARK: Permissions

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Two permissions, both yours to give")).font(.system(size: 24, weight: .semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Text(tr("macOS asks for these before an app may move or picture other apps' icons. You can also do this later."))
                .font(.system(size: 14)).foregroundStyle(Color.muted).padding(.top, 8).padding(.bottom, 26).fixedSize(horizontal: false, vertical: true)
            Hairline()
            permission(tr("Accessibility"), tr("Needed. Spill moves icons and opens their menus with it."), model.accessibility, model.allowAccessibility)
            permission(tr("Screen Recording"), tr("Optional. Spill pictures the icons themselves, nothing else, and keeps no pictures. Without it you see app icons."),
                       model.screenRecording, model.allowScreenRecording)
        }
        .frame(width: 540, alignment: .leading)
        .task {
            // Allowed in System Settings meanwhile: the tick appears by itself.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                model.accessibility = AXIsProcessTrusted()
                model.screenRecording = CGPreflightScreenCaptureAccess()
            }
        }
    }

    private func permission(_ title: String, _ detail: String, _ allowed: Bool, _ allow: @escaping () -> Void) -> some View {
        CardRow(title: title, detail: detail) {
            if allowed {
                Label(tr("Allowed"), systemImage: "checkmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.seal)
            } else {
                Button(tr("Allow…"), action: allow)
            }
        }
    }

    // MARK: Settings

    @AppStorage("clickNotch") private var clickNotch = true
    @AppStorage(Updater.automaticKey) private var autoUpdate = true

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Ready when you are")).font(.system(size: 24, weight: .semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Text(tr("These suit most people. All of them are in Settings, General: right-click Spill's icon."))
                .font(.system(size: 14)).foregroundStyle(Color.muted).padding(.top, 8).padding(.bottom, 26)
            Hairline()
            CardRow(title: tr("Click the notch"), detail: tr("Clicking the camera housing opens Spill.")) {
                Toggle(tr("Click the notch"), isOn: $clickNotch).toggleStyle(.switch).labelsHidden()
            }
            CardRow(title: tr("Open at login"), detail: tr("Start Spill when you log in.")) {
                Toggle(tr("Open at login"), isOn: $model.atLogin).toggleStyle(.switch).labelsHidden()
            }
            CardRow(title: tr("Update automatically"), detail: tr("The only thing Spill uses the network for. Nothing about you or your Mac is sent.")) {
                Toggle(tr("Update automatically"), isOn: $autoUpdate).toggleStyle(.switch).labelsHidden()
            }
        }
        .frame(width: 540, alignment: .leading)
    }
}

/// The top of a MacBook's screen, large enough to handle: a menu bar with a notch and a few icons that behave as the real ones.
struct SampleBar: View {
    @ObservedObject var model: WelcomeModel
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var glow = false

    private let bar: CGFloat = 44, notch: CGFloat = 190
    /// Left to right; the first is the one to tuck.
    private let icons = ["fan", "calendar", "wifi", "battery.100"]
    private let covered = ["cloud", "shield"]
    private let slot: CGFloat = 46
    private var flow: WelcomeFlow { model.flow }

    var body: some View {
        GeometryReader { space in
            let mid = space.size.width / 2
            let first = mid + notch / 2 + 24 + slot   // the slot after Spill's own icon
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.87, green: 0.55, blue: 0.40), Color(red: 0.36, green: 0.30, blue: 0.42)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                Rectangle().fill(.white.opacity(0.82)).frame(height: bar)
                HStack(spacing: 18) {
                    Image(systemName: "apple.logo").font(.system(size: 15))
                    Text(verbatim: Lang.chinese ? "访达" : "Finder").fontWeight(.semibold)
                    Text(verbatim: Lang.chinese ? "文件" : "File")
                    Text(verbatim: Lang.chinese ? "编辑" : "Edit")
                }
                .font(.system(size: 14)).foregroundStyle(.black.opacity(0.75)).frame(height: bar).padding(.leading, 22)
                .accessibilityHidden(true)

                Image(nsImage: Art.glyph(width: 26, height: 21)).renderingMode(.template).foregroundStyle(.black.opacity(0.8))
                    .position(x: flow.isTucked && !flow.menuIsOpen ? first : first - slot, y: bar / 2).accessibilityHidden(true)
                ForEach(Array(icons.enumerated()), id: \.offset) { i, symbol in
                    if i > 0 { icon(symbol).position(x: first + CGFloat(i) * slot, y: bar / 2).accessibilityHidden(true) }
                }

                // The notch, and what grows out of it.
                island.frame(width: islandSize.width, height: islandSize.height)
                    .position(x: mid, y: islandSize.height / 2)
                if flow.menuIsOpen { menu.position(x: first + 62, y: bar + 62).transition(.opacity.combined(with: .offset(y: -8))) }
                // Always there, only faded, so that it is never taken away in the middle of its own drag.
                let out = !flow.isTucked || flow.menuIsOpen
                sample.scaleEffect(out ? 1 : 0.3).opacity(out ? 1 : 0)
                    .overlay(Handle(moved: { model.drag = $0 }, released: { drop($0, from: first, to: mid) }))
                    .allowsHitTesting(flow.step == .drag)
                    .position(x: first, y: bar / 2)
                    .offset(model.drag)
                    .accessibilityHidden(!out)
            }
            .clipped()
        }
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true } } else { glow = true } }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(.black.opacity(0.8)).frame(width: slot - 6, height: bar - 8)
    }

    /// The glow on whatever is to be used next.
    private func halo<S: InsettableShape>(_ shape: S, on: Bool) -> some View {
        shape.strokeBorder(Color.seal, lineWidth: 2.5).shadow(color: Color.seal.opacity(0.9), radius: glow ? 9 : 2)
            .opacity(on ? (glow ? 1 : 0.55) : 0).allowsHitTesting(false)
    }

    /// The icon to tuck. Dragged by hand, or just clicked; VoiceOver presses it, and Return is Continue.
    private var sample: some View {
        icon(icons[0]).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(model.drag == .zero ? 0 : 0.9)))
            .overlay(halo(RoundedRectangle(cornerRadius: 8, style: .continuous), on: flow.step == .drag)).contentShape(Rectangle())
            .accessibilityElement().accessibilityLabel(tr("Fan Control")).accessibilityAddTraits(.isButton)
            .accessibilityAction { model.go { $0.did(.drag) } }
    }

    private func near(_ d: CGSize, from: CGFloat, to: CGFloat) -> Bool { abs(from + d.width - to) < notch / 2 + 26 && d.height < 110 }

    /// Let go over the notch, or just clicked: tucked. Anywhere else it springs back.
    private func drop(_ by: CGSize, from: CGFloat, to: CGFloat) {
        guard flow.step == .drag else { return }
        if by == .zero || near(by, from: from, to: to) { model.go { $0.did(.drag) } } else {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { model.drag = .zero }
        }
    }

    private var islandSize: CGSize {
        if flow.panelIsOpen { return CGSize(width: 330, height: bar + 146) }
        if model.drag != .zero { return CGSize(width: notch + 60, height: bar + 46) }
        return CGSize(width: notch, height: bar)
    }

    private var island: some View {
        ZStack(alignment: .top) {
            if islandSize.height > bar { IslandShape(notchWidth: notch, barHeight: bar).fill(.black) }
            UnevenRoundedRectangle(bottomLeadingRadius: 13, bottomTrailingRadius: 13, style: .continuous).fill(.black).frame(width: notch, height: bar)
            if flow.panelIsOpen { panel.padding(.top, bar + 16).transition(.opacity) } else if model.drag != .zero {
                Text(tr("Drop it here")).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85)).padding(.top, bar + 13)
            }
            Button { model.go { $0.did(.open) } } label: { Color.clear.frame(width: notch, height: bar).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(flow.step != .open)
                .overlay(halo(UnevenRoundedRectangle(bottomLeadingRadius: 13, bottomTrailingRadius: 13, style: .continuous), on: flow.step == .open && !flow.done))
                .accessibilityLabel(tr("The notch")).accessibilityHidden(flow.step != .open)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Arrangement.panelSentence(count: covered.count + 1)).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
            HStack(spacing: 6) {
                tile(covered[0], tr("Cloud Sync"), use: false)
                tile(covered[1], "VPN", use: false)
                tile(icons[0], tr("Fan Control"), use: true)
            }
        }
        .frame(width: 290, alignment: .leading)
    }

    /// Any of them opens: what looks clickable is clickable.
    private func tile(_ symbol: String, _ name: String, use: Bool) -> some View {
        Button { model.go { $0.did(.click) } } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(.white).frame(height: 24)
                Text(name).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
            .frame(width: 92, height: 78)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(use ? 0.08 : 0)))
            .overlay(halo(RoundedRectangle(cornerRadius: 10, style: .continuous), on: use)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(tr("Fan Control")).fontWeight(.semibold)
            Rectangle().fill(.black.opacity(0.12)).frame(height: 1)
            Label(tr("Automatic"), systemImage: "checkmark")
            Label { Text(tr("Full speed")) } icon: { Image(systemName: "checkmark").opacity(0) }
        }
        .font(.system(size: 13)).foregroundStyle(.black.opacity(0.85)).padding(12).frame(width: 164, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.95)).shadow(color: .black.opacity(0.3), radius: 12, y: 5))
        .accessibilityElement(children: .combine)
    }
}

/// Follows a press, as a click or a drag, also when the window was not in front yet.
private struct Handle: NSViewRepresentable {
    var moved: (CGSize) -> Void
    /// How far it was dragged; zero for a click.
    var released: (CGSize) -> Void

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) { view.owner = self }

    final class View: NSView {
        var owner: Handle?
        private var start: NSPoint?
        private var by = CGSize.zero
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { start = event.locationInWindow; by = .zero }
        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            let d = CGSize(width: event.locationInWindow.x - start.x, height: start.y - event.locationInWindow.y)
            if by != .zero || hypot(d.width, d.height) > 4 { by = d; owner?.moved(d) }
        }
        override func mouseUp(with event: NSEvent) {
            guard start != nil else { return }
            start = nil
            owner?.released(by)
        }
    }
}
