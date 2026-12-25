import Foundation

/// Where the user wants an item to live.
public enum Placement: String, Codable, CaseIterable, Sendable, Identifiable {
    /// In the menu bar, wherever macOS has room for it.
    case menuBar
    /// Tucked away: out of the menu bar, one click from Spill.
    case spill
    /// Tucked away for good: out of the menu bar and not listed in Spill either.
    case hidden

    public var id: String { rawValue }
}

extension MenuBarItem {
    /// macOS's own owners: their items carry static labels ("Siri", "Wi‑Fi"), unlike apps whose label shows live values.
    static let systemOwners: Set<String> = ["Control Center", "SystemUIServer", "TextInputMenuAgent"]

    /// An identity that survives relaunches (window IDs do not): the owning app plus the item's accessibility
    /// identifier when it has one. For macOS's own items without an identifier the static label is used, so that
    /// two items of one owner ("Siri" and the unlabeled one) are never mistaken for each other. Labels of other apps
    /// are not used, they carry live values ("75.7°C").
    public var key: String {
        let base = bundleID ?? app
        if let identifier { return "\(base)#\(identifier)" }
        if Self.systemOwners.contains(app), let name, !name.isEmpty { return "\(base)#~\(shortName)" }
        return "\(base)#"
    }

    /// A short name for tiles and rows: the app, or for macOS's own items the item ("Wi‑Fi", "Battery").
    public var shortName: String {
        if Self.systemOwners.contains(app), let name, !name.isEmpty {
            let first = name.split(whereSeparator: { $0 == "," || $0 == "–" }).first.map { $0.trimmingCharacters(in: .whitespaces) }
            if let first, !first.isEmpty { return first }
        }
        return app
    }
}

/// What the user chose, kept in `UserDefaults`.
public struct PlacementStore {
    private let defaults: UserDefaults
    private let storageKey = "placements"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var all: [String: Placement] {
        guard let data = defaults.data(forKey: storageKey),
              let raw = try? JSONDecoder().decode([String: Placement].self, from: data) else { return [:] }
        return raw
    }

    public func placement(for item: MenuBarItem) -> Placement? { all[item.key] }

    private let anchorKey = "anchors"

    /// The item that sat just right of `item` when it was tucked, so that "Menu bar" can put it back there.
    public func anchor(for item: MenuBarItem) -> String? {
        guard let data = defaults.data(forKey: anchorKey),
              let all = try? JSONDecoder().decode([String: String].self, from: data) else { return nil }
        return all[item.key]
    }

    public func setAnchor(_ neighbour: MenuBarItem?, for item: MenuBarItem) {
        var all: [String: String] = [:]
        if let data = defaults.data(forKey: anchorKey), let old = try? JSONDecoder().decode([String: String].self, from: data) { all = old }
        all[item.key] = neighbour?.key
        if let data = try? JSONEncoder().encode(all) { defaults.set(data, forKey: anchorKey) }
    }

    private let rowKey = "externalOrder"

    /// The menu bar as it last was on an external display, left to right, so that it looks the same next time.
    public var externalOrder: [String] {
        get { defaults.stringArray(forKey: rowKey) ?? [] }
        nonmutating set { if newValue != externalOrder { defaults.set(newValue, forKey: rowKey) } }
    }

    public func set(_ placement: Placement, for item: MenuBarItem) {
        var current = all
        current[item.key] = placement
        if let data = try? JSONEncoder().encode(current) { defaults.set(data, forKey: storageKey) }
    }
}

/// Pure rules for what is shown where. No system calls, so it is unit-tested.
public enum Arrangement {
    /// What the user sees for `item`: their choice if they made one, otherwise what the menu bar does.
    /// An item macOS cannot move is always in the menu bar.
    public static func effective(_ item: MenuBarItem, stored: [String: Placement]) -> Placement {
        if item.isImmovable { return .menuBar }
        if let chosen = stored[item.key] {
            // "Menu bar" is a wish: if there is no room, macOS tucks the item anyway.
            return chosen == .menuBar && !item.state.isReachable ? .spill : chosen
        }
        return item.state.isReachable ? .menuBar : .spill
    }

    /// Whether an item with this choice is kept out of the menu bar right now. Spill is for the notch: items set
    /// to Spill are tucked only while the menu bar is on a notched display; on an external display, where there
    /// is room, they stay in the menu bar and Spill does nothing. Hidden ones stay out everywhere.
    public static func keptOut(_ choice: Placement?, notched: Bool) -> Bool {
        switch choice {
        case .hidden: return true
        case .spill: return notched
        case .menuBar, nil: return false
        }
    }

    /// The items Spill lists in its panel: out of reach, and not hidden for good.
    public static func panelItems(_ items: [MenuBarItem], stored: [String: Placement]) -> [MenuBarItem] {
        ordered(items).filter { !$0.state.isReachable && effective($0, stored: stored) == .spill }
    }

    public struct Counts: Equatable, Sendable {
        public var menuBar = 0, spill = 0, hidden = 0
        public var total: Int { menuBar + spill + hidden }
    }

    public static func counts(_ items: [MenuBarItem], stored: [String: Placement]) -> Counts {
        var c = Counts()
        for item in items {
            switch effective(item, stored: stored) {
            case .menuBar: c.menuBar += 1
            case .spill: c.spill += 1
            case .hidden: c.hidden += 1
            }
        }
        return c
    }

    /// Menu bar order, left to right.
    public static func ordered(_ items: [MenuBarItem]) -> [MenuBarItem] {
        items.sorted { ($0.frame.minX, $0.windowID) < ($1.frame.minX, $1.windowID) }
    }

    public struct Move: Equatable, Sendable {
        public var key: String
        public var leftOf: String
        public init(key: String, leftOf: String) { self.key = key; self.leftOf = leftOf }
    }

    /// The moves that put the `movable` items back where they were in `saved`, given the row as it is now (both left
    /// to right). Everything else stays put, items `saved` does not know are passed over, and an item already in
    /// its place is not touched. Right to left, so that each one lands next to a neighbour that is already right.
    public static func restoring(_ saved: [String], in row: [String], movable: Set<String>) -> [Move] {
        func once(_ keys: [String]) -> [String] {
            let n = Dictionary(keys.map { ($0, 1) }, uniquingKeysWith: +)
            return keys.filter { n[$0] == 1 }
        }
        let known = Set(once(saved)).intersection(once(row))
        let target = once(saved).filter(known.contains)
        var now = row.filter(known.contains)
        var moves: [Move] = []
        for (key, next) in zip(target, target.dropFirst()).reversed() where movable.contains(key) {
            guard let i = now.firstIndex(of: key), let j = now.firstIndex(of: next), i + 1 != j else { continue }
            moves.append(Move(key: key, leftOf: next))
            now.remove(at: i)
            now.insert(key, at: now.firstIndex(of: next)!)
        }
        return moves
    }

    // MARK: - Sentences

    private static let words = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"]

    /// "Five items are tucked away."
    public static func panelSentence(count: Int, chinese: Bool = Lang.chinese) -> String {
        if chinese { return count == 0 ? "没有收起的图标。" : "收起了 \(count) 个图标。" }
        switch count {
        case 0: return "Nothing is tucked away."
        case 1: return "One item is tucked away."
        default: return "\(count < words.count ? words[count] : String(count)) items are tucked away."
        }
    }

    public static func panelHint(count: Int, chinese: Bool = Lang.chinese) -> String {
        if chinese { return count == 0 ? "菜单栏里都放得下。" : "点一个就能打开，往上拖可以放回菜单栏。" }
        return count == 0 ? "Everything fits in your menu bar." : "Click one to open it. Drag it up to put it back."
    }

    /// "You have 12 menu bar items. Eight are in the menu bar, three are in Spill, one is hidden."
    public static func summary(_ c: Counts, chinese: Bool = Lang.chinese) -> String {
        if chinese {
            var parts = ["菜单栏 \(c.menuBar) 个", "Spill \(c.spill) 个"]
            if c.hidden > 0 { parts.append("隐藏 \(c.hidden) 个") }
            return "你有 \(c.total) 个菜单栏图标：" + parts.joined(separator: "，") + "。"
        }
        func n(_ v: Int) -> String { v == 0 ? "none" : (v < words.count ? words[v].lowercased() : String(v)) }
        var parts: [String] = []
        parts.append("\(n(c.menuBar)) in the menu bar")
        parts.append("\(n(c.spill)) in Spill")
        if c.hidden > 0 { parts.append("\(n(c.hidden)) hidden") }
        let list = parts.count == 3 ? "\(parts[0]), \(parts[1]) and \(parts[2])" : "\(parts[0]) and \(parts[1])"
        return "You have \(c.total) menu bar items: \(list)."
    }
}
