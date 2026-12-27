import CoreGraphics
import XCTest
@testable import SpillCore

final class PlacementTests: XCTestCase {
    func item(_ id: CGWindowID, _ app: String, bundle: String? = nil, name: String? = nil, identifier: String? = nil,
              x: CGFloat = 100, state: ItemState) -> MenuBarItem {
        MenuBarItem(windowID: id, pid: 100, app: app, bundleID: bundle, name: name, identifier: identifier,
                    frame: CGRect(x: x, y: 0, width: 38, height: 33), isOnScreen: state == .visible, state: state)
    }

    func testKeySurvivesRelaunchAndIgnoresLiveLabels() {
        let a = item(1, "Macs Fan Control", bundle: "com.crystalidea.MacsFanControl", name: "Macs Fan Control – 75.7°C", state: .visible)
        let b = item(99, "Macs Fan Control", bundle: "com.crystalidea.MacsFanControl", name: "Macs Fan Control – 62°C", state: .behindNotch)
        XCTAssertEqual(a.key, b.key)
        let wifi = item(2, "Control Center", bundle: "com.apple.controlcenter", identifier: "com.apple.menuextra.wifi", state: .visible)
        let bt = item(3, "Control Center", bundle: "com.apple.controlcenter", identifier: "com.apple.menuextra.bluetooth", state: .visible)
        XCTAssertNotEqual(wifi.key, bt.key)
    }

    func testSystemItemsOfOneOwnerDoNotShareAKey() {
        let siri = item(1, "SystemUIServer", bundle: "com.apple.systemuiserver", name: "Siri", state: .visible)
        let unlabeled = item(2, "SystemUIServer", bundle: "com.apple.systemuiserver", name: nil, state: .visible)
        let other = item(3, "SystemUIServer", bundle: "com.apple.systemuiserver", name: "Time Machine", state: .visible)
        XCTAssertEqual(Set([siri.key, unlabeled.key, other.key]).count, 3)
        // an app's own live label never enters the key
        let a = item(4, "Macs Fan Control", bundle: "x", name: "Macs Fan Control – 75°C", state: .visible)
        let b = item(5, "Macs Fan Control", bundle: "x", name: "Macs Fan Control – 60°C", state: .visible)
        XCTAssertEqual(a.key, b.key)
    }

    func testShortNameUsesTheItemForSystemOwnersAndTheAppOtherwise() {
        XCTAssertEqual(item(1, "Control Center", name: "Wi‑Fi, connected, 3 bars", state: .visible).shortName, "Wi‑Fi")
        XCTAssertEqual(item(2, "SystemUIServer", name: "Siri", state: .visible).shortName, "Siri")
        XCTAssertEqual(item(3, "Macs Fan Control", name: "Macs Fan Control – 75.7°C", state: .visible).shortName, "Macs Fan Control")
        XCTAssertEqual(item(4, "Control Center", name: nil, state: .visible).shortName, "Control Center")
    }

    func testEffectivePlacement() {
        let visible = item(1, "A", bundle: "a", state: .visible)
        let behind = item(2, "B", bundle: "b", state: .behindNotch)
        let clock = item(3, "Control Center", bundle: "com.apple.controlcenter", identifier: "com.apple.menuextra.clock", state: .visible)
        XCTAssertEqual(Arrangement.effective(visible, stored: [:]), .menuBar)
        XCTAssertEqual(Arrangement.effective(behind, stored: [:]), .spill, "pushed out by the notch counts as Spill")
        XCTAssertEqual(Arrangement.effective(visible, stored: [visible.key: .hidden]), .hidden)
        XCTAssertEqual(Arrangement.effective(behind, stored: [behind.key: .menuBar]), .spill, "a wish without room is still tucked")
        XCTAssertEqual(Arrangement.effective(clock, stored: [clock.key: .hidden]), .menuBar, "macOS keeps the clock in view")
    }

    func testPanelListsOnlyWhatIsOutOfReachAndNotHidden() {
        let a = item(1, "A", bundle: "a", x: 10, state: .behindNotch)
        let b = item(2, "B", bundle: "b", x: 50, state: .behindNotch)
        let c = item(3, "C", bundle: "c", x: 700, state: .visible)
        let d = item(4, "D", bundle: "d", x: -9000, state: .hidden)
        let stored: [String: Placement] = [b.key: .hidden]
        let panel = Arrangement.panelItems([c, d, b, a], stored: stored)
        XCTAssertEqual(panel.map(\.windowID), [4, 1], "visible items are never repeated; hidden-for-good ones are left out; menu bar order")
    }

    func testCountsAndSentences() {
        let items = [
            item(1, "A", bundle: "a", state: .visible), item(2, "B", bundle: "b", state: .visible),
            item(3, "C", bundle: "c", state: .behindNotch), item(4, "D", bundle: "d", state: .visible),
        ]
        let stored = [items[3].key: Placement.hidden]
        let c = Arrangement.counts(items, stored: stored)
        XCTAssertEqual(c, .init(menuBar: 2, spill: 1, hidden: 1))
        XCTAssertEqual(Arrangement.summary(c, chinese: false), "You have 4 menu bar items: two in the menu bar, one in Spill and one hidden.")
        XCTAssertEqual(Arrangement.panelSentence(count: 5, chinese: false), "Five items are tucked away.")
        XCTAssertEqual(Arrangement.panelSentence(count: 1, chinese: false), "One item is tucked away.")
        XCTAssertEqual(Arrangement.panelSentence(count: 0, chinese: false), "Nothing is tucked away.")
        XCTAssertEqual(Arrangement.panelSentence(count: 14, chinese: false), "14 items are tucked away.")
        XCTAssertEqual(Arrangement.summary(c, chinese: true), "你有 4 个菜单栏图标：菜单栏 2 个，Spill 1 个，隐藏 1 个。")
        XCTAssertEqual(Arrangement.panelSentence(count: 5, chinese: true), "收起了 5 个图标。")
        XCTAssertEqual(Arrangement.panelSentence(count: 0, chinese: true), "没有收起的图标。")
    }

    func testStoreRoundTrips() {
        let suite = UserDefaults(suiteName: "spill-tests-\(UUID().uuidString)")!
        let store = PlacementStore(defaults: suite)
        let a = item(1, "A", bundle: "a", state: .visible)
        XCTAssertNil(store.placement(for: a))
        store.set(.hidden, for: a)
        XCTAssertEqual(store.placement(for: a), .hidden)
        store.set(.menuBar, for: a)
        XCTAssertEqual(PlacementStore(defaults: suite).placement(for: a), .menuBar)
    }

    func testSpillStandsAsideOffTheNotch() {
        XCTAssertTrue(Arrangement.keptOut(.spill, notched: true))
        XCTAssertFalse(Arrangement.keptOut(.spill, notched: false), "on an external display Spill items stay in the menu bar")
        XCTAssertTrue(Arrangement.keptOut(.hidden, notched: false), "hidden stays hidden everywhere")
        XCTAssertFalse(Arrangement.keptOut(.menuBar, notched: true))
        XCTAssertFalse(Arrangement.keptOut(nil, notched: true))
    }
}
