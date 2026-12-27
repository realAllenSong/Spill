import Foundation

/// Reads from an app's path whether it is where it should stay, or on its way to being installed.
public enum InstallPlace {
    /// The mounted disk image an app was opened from ("/Volumes/Spill/Spill.app" gives "/Volumes/Spill"). Nil for an app
    /// deeper down on a disk, where someone chose to keep it.
    public static func volume(of path: String) -> String? {
        let parts = path.split(separator: "/")
        return parts.count == 3 && parts[0] == "Volumes" ? "/Volumes/" + parts[1] : nil
    }

    /// In Downloads, straight there or in the folder an unzipped download makes.
    public static func isDownload(_ path: String, home: String) -> Bool { path.hasPrefix(home + "/Downloads/") }

    /// On a read-only disk image, in Downloads, loose on the Desktop, or run by macOS from its hidden copy of a
    /// download. Anywhere else (Applications, a tools folder, a developer's build, an external drive) it just runs.
    public static func isPassingThrough(_ path: String, home: String, volumeIsReadOnly: (String) -> Bool) -> Bool {
        if path.contains("/AppTranslocation/") || isDownload(path, home: home) { return true }
        if let volume = volume(of: path) { return volumeIsReadOnly(volume) }
        let desktop = home + "/Desktop/"
        return path.hasPrefix(desktop) && !path.dropFirst(desktop.count).contains("/")
    }

    public enum Existing: Equatable, Sendable { case none, same, older, newer }

    /// What is installed already, next to the one being installed (version, then build number).
    public static func compare(installed: (version: String, build: String)?, with mine: (version: String, build: String)) -> Existing {
        guard let installed else { return .none }
        if Updates.isNewer(installed.version, than: mine.version) { return .newer }
        if Updates.isNewer(mine.version, than: installed.version) { return .older }
        if Updates.isNewer(installed.build, than: mine.build) { return .newer }
        return installed.build == mine.build ? .same : .older
    }
}
