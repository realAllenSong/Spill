import AppKit
import Combine
import SpillCore

/// One menu bar item with its picture.
struct Entry: Identifiable {
    var item: MenuBarItem
    var image: NSImage
    var isCapture: Bool
    var id: CGWindowID { item.windowID }
}

/// What the panel and the settings window show: every item, what the user chose, what needs attention.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var stored: [String: Placement] = [:]
    @Published private(set) var permissions = Snapshot.Permissions(accessibility: true, screenRecording: true)
    @Published private(set) var otherManagers: [String] = []
    @Published private(set) var hasNotch = false
    /// Items being moved right now.
    @Published var moving: Set<CGWindowID> = []
    let store: PlacementStore

    init(store: PlacementStore = PlacementStore()) { self.store = store }

    func refresh(snapshot snap: Snapshot = Enumerator.snapshot()) {
        apply(snap, Self.pictures(for: snap))
    }

    private var refreshing = false
    private var freshWanted = false

    /// Reads the menu bar off the main thread (accessibility labels and pictures take about half a second) and
    /// updates when done, so the panel can open at once with what was read last time. `retakeChanged` (the
    /// panel is opening) retakes the pictures of items whose label or width changed since they were taken, so
    /// a temperature shows its current value; background reads never retake.
    func refreshInBackground(retakeChanged: Bool = false) {
        guard !refreshing else {
            if retakeChanged { freshWanted = true }
            return
        }
        refreshing = true
        let displays = Enumerator.displays()
        Task.detached(priority: .userInitiated) {
            let snap = Enumerator.snapshot(displays: displays)
            let pictures = Self.pictures(for: snap, retakeChanged: retakeChanged)
            await MainActor.run {
                self.apply(snap, pictures)
                self.refreshing = false
                if self.freshWanted {
                    self.freshWanted = false
                    self.refreshInBackground(retakeChanged: true)
                }
            }
        }
    }

    /// Pictures already taken, one per window. Any capture of another app's window turns on macOS's
    /// "Screen Recording is in use" indicator for several seconds, and that indicator takes a slot right of the
    /// notch, pushing the items there behind it. So each item is captured once, and again only when its window
    /// is new (its app restarted), or when the panel opens and its label or width changed.
    nonisolated private static let cache = PictureCache()
    /// When Spill last captured anything; the menu bar jiggles for a few seconds after that.
    nonisolated static var lastCapture: Date? { cache.lastCapture }

    nonisolated private static func pictures(for snap: Snapshot, retakeChanged: Bool = false) -> [Entry] {
        let entries = snap.items.filter { !$0.isIdleIndicator && !$0.isRecordingIndicator }.map { item in
            if snap.permissions.screenRecording, let image = cache.image(for: item, retakeChanged: retakeChanged) {
                return Entry(item: item, image: image, isCapture: true)
            }
            return Entry(item: item, image: fallbackImage(for: item), isCapture: false)
        }
        cache.prune(keeping: Set(snap.items.map(\.windowID)))
        return entries
    }

    private var retaking = false

    /// While the panel is open: takes the tucked items' pictures again (window captures only, no labels, a
    /// few milliseconds), so a live label such as a temperature keeps moving in the panel.
    func retakeTucked() {
        guard !retaking, permissions.screenRecording else { return }
        let tucked = entries.filter { $0.isCapture && $0.item.state != .visible }.map(\.item)
        guard !tucked.isEmpty else { return }
        retaking = true
        Task.detached(priority: .userInitiated) {
            var fresh: [CGWindowID: NSImage] = [:]
            for item in tucked { if let image = Self.cache.retake(item) { fresh[item.windowID] = image } }
            let images = fresh
            await MainActor.run {
                self.retaking = false
                guard !images.isEmpty else { return }
                self.entries = self.entries.map { e in
                    guard let image = images[e.id] else { return e }
                    var e = e
                    e.image = image
                    return e
                }
            }
        }
    }

    private func apply(_ snap: Snapshot, _ pictures: [Entry]) {
        entries = pictures
        stored = store.all
        permissions = snap.permissions
        otherManagers = snap.otherBarManagers
        hasNotch = snap.displays.contains { $0.notch != nil }
    }

    /// A fixed set of generic items, for README pictures and design checks (`spill render --demo`).
    static func demo() -> Library {
        let library = Library(store: PlacementStore(defaults: UserDefaults(suiteName: "spill-demo-\(UUID().uuidString)")!))
        func make(_ id: CGWindowID, _ name: String, _ symbol: String, _ app: String, x: CGFloat, state: ItemState,
                  identifier: String? = nil) -> Entry {
            let item = MenuBarItem(windowID: id, pid: 1, app: app, bundleID: "demo.\(id)", name: name == app ? nil : name,
                                   identifier: identifier, frame: CGRect(x: x, y: 0, width: 36, height: 24),
                                   isOnScreen: state == .visible, state: state)
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
            image.isTemplate = true
            return Entry(item: item, image: image, isCapture: true)
        }
        library.entries = [
            make(1, "Timer", "stopwatch", "Timer", x: -50, state: .hidden),
            make(2, "Mouse Utility", "computermouse", "Mouse Utility", x: 0, state: .behindNotch),
            make(3, "VPN", "shield", "VPN", x: 40, state: .behindNotch),
            make(4, "Cloud Sync", "cloud", "Cloud Sync", x: 80, state: .behindNotch),
            make(5, "Chat", "bubble.left", "Chat", x: 120, state: .behindNotch),
            make(6, "Clipboard", "list.clipboard", "Clipboard", x: 160, state: .behindNotch),
            make(7, "Fan Control", "fan", "Fan Control", x: 900, state: .visible),
            make(8, "Calendar", "calendar", "Calendar", x: 940, state: .visible),
            make(9, "Wi‑Fi", "wifi", "Control Center", x: 980, state: .visible, identifier: "demo.wifi"),
            make(10, "Battery", "battery.100", "Control Center", x: 1020, state: .visible, identifier: "demo.battery"),
            make(11, "Sound", "speaker.wave.2", "Control Center", x: 1060, state: .visible, identifier: "demo.sound"),
            make(12, "Bluetooth", "antenna.radiowaves.left.and.right", "Control Center", x: 1100, state: .visible, identifier: "demo.bluetooth"),
            make(13, "Clock", "clock", "Control Center", x: 1140, state: .visible, identifier: "com.apple.menuextra.clock"),
        ]
        library.stored = [library.entries[0].item.key: .hidden]
        library.hasNotch = true
        return library
    }

    /// Sample items only: that many of them tucked, as if apps had come and gone (`spill soak`).
    func setSamples(_ tucked: Int) {
        let kept = entries.filter { $0.item.state == .visible }
        entries = (0..<tucked).map { i in
            let item = MenuBarItem(windowID: CGWindowID(1000 + i), pid: 1, app: "Sample \(i)", bundleID: "demo.sample.\(i)", name: nil,
                                   identifier: nil, frame: CGRect(x: CGFloat(i) * 40 - 4000, y: 0, width: 36, height: 24),
                                   isOnScreen: false, state: .hidden)
            return Entry(item: item, image: Self.fallbackImage(for: item), isCapture: true)
        } + kept
    }

    func effective(_ entry: Entry) -> Placement { Arrangement.effective(entry.item, stored: stored) }

    /// What the panel lists.
    var tucked: [Entry] {
        let ids = Arrangement.panelItems(entries.map(\.item), stored: stored).map(\.windowID)
        return ids.compactMap { id in entries.first { $0.id == id } }
    }

    var counts: Arrangement.Counts { Arrangement.counts(entries.map(\.item), stored: stored) }

    /// Entries in menu bar order, grouped by what the user sees.
    func group(_ placement: Placement) -> [Entry] {
        Arrangement.ordered(entries.map(\.item)).compactMap { item in
            entries.first { $0.id == item.windowID }
        }.filter { effective($0) == placement }
    }

    /// At most one line that needs the user, in the order of importance.
    var note: (text: String, action: Note.Action)? {
        if !permissions.accessibility { return (tr("Spill needs Accessibility to open these."), .accessibility) }
        if let other = otherManagers.first { return (trQuitFirst(other), .none) }
        if !permissions.screenRecording { return (tr("Allow Screen Recording to show the real icons."), .screenRecording) }
        return nil
    }

    enum Note { enum Action { case accessibility, screenRecording, none } }

    func setStored(_ placement: Placement, for item: MenuBarItem) {
        store.set(placement, for: item)
        stored = store.all
    }

    nonisolated static func fallbackImage(for item: MenuBarItem) -> NSImage {
        let icon = NSRunningApplication(processIdentifier: item.pid)?.icon
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        let size = NSSize(width: 26, height: 22)
        return NSImage(size: size, flipped: false) { rect in
            icon.draw(in: NSRect(x: (rect.width - 18) / 2, y: (rect.height - 18) / 2, width: 18, height: 18))
            return true
        }
    }
}

/// Captured item pictures, shared by the main thread and background reads.
final class PictureCache: @unchecked Sendable {
    private struct Shot { var image: NSImage?; var look: String }
    private var shots: [CGWindowID: Shot] = [:]
    private let lock = NSLock()
    private(set) var lastCapture: Date?

    /// Each item is captured once, and again when its window is new (its app restarted) or, with
    /// `retakeChanged`, when its label or width differs from when it was taken. Retaking in the background
    /// whenever a temperature changed lit macOS's recording indicator every minute or two and shoved the
    /// items next to the notch about, so that only happens as the panel opens.
    func image(for item: MenuBarItem, retakeChanged: Bool = false) -> NSImage? {
        let look = "\(Int(item.frame.width.rounded()))|\(item.displayName)"
        lock.lock()
        if let shot = shots[item.windowID], !retakeChanged || (shot.look == look && shot.image != nil) {
            lock.unlock()
            return shot.image
        }
        lock.unlock()
        var image: NSImage?
        if let cg = Capture.image(of: item) {
            let picture = NSImage(cgImage: cg, size: item.frame.size)
            // A silhouette is redrawn in ink, so it reads on light and dark paper; coloured icons stay as they are.
            picture.isTemplate = Capture.isMonochrome(cg)
            image = picture
        }
        lock.lock()
        // On macOS 27 only an item in view can be pictured: keep the picture it had, and look again once it is back.
        if image == nil, SharedBar.isUsed, !item.isOnScreen {
            defer { lock.unlock() }
            return shots[item.windowID]?.image
        }
        // An item that draws nothing (an app still starting, an empty status window) is remembered too, and
        // tried again only as the panel opens: retrying it on every background read lit the indicator each time.
        shots[item.windowID] = Shot(image: image, look: look)
        lastCapture = Date()
        lock.unlock()
        return image
    }

    /// Captures the item again whatever was taken before; nil (and the old picture kept) when it draws nothing.
    func retake(_ item: MenuBarItem) -> NSImage? {
        guard let cg = Capture.image(of: item) else { return nil }
        // Sized from the capture itself: a label that grew or shrank since the last read keeps its proportions.
        let scale = max(1, CGFloat(cg.height) / max(item.frame.height, 1))
        let picture = NSImage(cgImage: cg, size: CGSize(width: CGFloat(cg.width) / scale, height: CGFloat(cg.height) / scale))
        picture.isTemplate = Capture.isMonochrome(cg)
        lock.lock()
        shots[item.windowID] = Shot(image: picture, look: "\(Int(item.frame.width.rounded()))|\(item.displayName)")
        lastCapture = Date()
        lock.unlock()
        return picture
    }

    func prune(keeping ids: Set<CGWindowID>) {
        lock.lock()
        shots = shots.filter { ids.contains($0.key) }
        lock.unlock()
    }
}
