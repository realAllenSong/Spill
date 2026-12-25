import AppKit
import SpillCore

/// The language Spill speaks: the Mac's, or one chosen for Spill alone (kept where System Settings, Language & Region
/// keeps it, so both always agree). Changing it redraws every open window at once.
@MainActor
final class Language: ObservableObject {
    enum Choice: String, CaseIterable, Identifiable {
        case system, english = "en", chinese = "zh-Hans"
        var id: String { rawValue }
    }

    static let shared = Language()
    private static let key = "AppleLanguages"
    @Published private(set) var chinese = Lang.chinese
    @Published private(set) var choice: Choice

    private init() {
        let own = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0)?[Self.key] as? [String] }?.first
        choice = own.map { $0.hasPrefix("zh") ? .chinese : .english } ?? .system
    }

    static var systemIsChinese: Bool {
        let list = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[key] as? [String] ?? Locale.preferredLanguages
        return Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: list).first?.hasPrefix("zh") ?? false
    }

    func choose(_ new: Choice) {
        if new == .system { UserDefaults.standard.removeObject(forKey: Self.key) } else { UserDefaults.standard.set([new.rawValue], forKey: Self.key) }
        choice = new
        Lang.chinese = new == .system ? Self.systemIsChinese : new == .chinese
        chinese = Lang.chinese
    }

    /// Picking the Mac's own language means following it.
    func speak(chinese: Bool) { choose(chinese == Self.systemIsChinese ? .system : (chinese ? .chinese : .english)) }
}
