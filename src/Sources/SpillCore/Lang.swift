import Foundation

/// Which language Spill speaks: Simplified Chinese when the app's preferred localization is Chinese (the
/// system language, or a per-app choice in System Settings, Language & Region), English otherwise.
public enum Lang {
    nonisolated(unsafe) public static var chinese: Bool = {
        if let forced = ProcessInfo.processInfo.environment["SPILL_LANG"] { return forced.hasPrefix("zh") }
        return Bundle.main.preferredLocalizations.first?.hasPrefix("zh") ?? false
    }()
}
