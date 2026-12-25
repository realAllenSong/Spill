import Foundation

/// The few lines shown once after an update: the bold sentence of each entry in CHANGELOG.md and CHANGELOG.zh.md.
/// scripts/whats-new.py writes them to Resources/WhatsNew.json, so they show offline; a test fails if it falls behind.
public enum WhatsNew {
    public struct Entry: Codable, Equatable, Sendable {
        public var version: String
        public var en: [String]
        public var zh: [String]
        public init(version: String, en: [String], zh: [String]) { self.version = version; self.en = en; self.zh = zh }
    }

    /// What to show now (empty: nothing) and the version to remember as seen.
    public struct Decision: Equatable, Sendable {
        public var entries: [Entry]
        public var record: String
    }

    /// A new install hears nothing. An update hears about every version since the last one seen, newest first; one from
    /// before versions were remembered hears about this version only.
    public static func decide(lastSeen: String?, current: String, usedBefore: Bool, entries: [Entry]) -> Decision {
        guard let lastSeen else {
            return Decision(entries: usedBefore ? entries.filter { $0.version == current } : [], record: current)
        }
        guard Updates.isNewer(current, than: lastSeen) else { return Decision(entries: [], record: lastSeen) }
        let news = entries.filter { Updates.isNewer($0.version, than: lastSeen) && !Updates.isNewer($0.version, than: current) }
            .sorted { Updates.isNewer($0.version, than: $1.version) }
        return Decision(entries: news, record: current)
    }

    public static func lines(_ entries: [Entry], chinese: Bool, limit: Int = 6) -> [String] {
        Array(entries.flatMap { chinese ? $0.zh : $0.en }.prefix(limit))
    }

    /// The bold sentences under each "## <version> (date)".
    public static func parse(_ changelog: String) -> [(version: String, lines: [String])] {
        var out: [(version: String, lines: [String])] = []
        for line in changelog.split(separator: "\n") {
            if line.hasPrefix("## ") {
                out.append((String(line.dropFirst(3).prefix { $0.isNumber || $0 == "." }), []))
            } else if line.hasPrefix("- **"), !out.isEmpty, let end = line.dropFirst(4).range(of: "**") {
                out[out.count - 1].lines.append(String(line[line.index(line.startIndex, offsetBy: 4)..<end.lowerBound]))
            }
        }
        return out.filter { !$0.lines.isEmpty }
    }
}
