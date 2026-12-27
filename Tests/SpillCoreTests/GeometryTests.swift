import CoreGraphics
import XCTest
@testable import SpillCore

/// Fixtures are the real window list of a 14" MacBook Pro (1496 x 967 pt, notch from x 668 to 828),
/// recorded with Bartender 5 running.
final class GeometryTests: XCTestCase {
    let display = DisplayGeometry(frame: CGRect(x: 0, y: 0, width: 1496, height: 967), menuBarHeight: 33,
                                  notch: CGRect(x: 668, y: 0, width: 160, height: 28), name: "Built-in")

    func w(_ id: CGWindowID, _ x: CGFloat, _ width: CGFloat, on: Bool, owner: String = "App", pid: pid_t = 100,
           layer: Int = 25, height: CGFloat = 33) -> WindowRecord {
        WindowRecord(windowID: id, pid: pid, ownerName: owner, frame: CGRect(x: x, y: 0, width: width, height: height),
                     isOnScreen: on, layer: layer)
    }

    lazy var recorded: [WindowRecord] = [
        w(148, -14563, 46, on: false, owner: "Bartender 5"),
        w(147, -14517, 5016, on: false, owner: "Bartender 5"),   // divider
        w(85, -9501, 38, on: false, owner: "石墨文档"),
        w(97, -4416, 38, on: false, owner: "Google Chrome"),
        w(8649, 0, 38, on: false, owner: "Logi Options+"),
        w(143, 0, 0, on: false, owner: "Bartender 5", height: 0),  // placeholder
        w(91, 661, 34, on: false, owner: "Keel"),
        w(70, 695, 38, on: false, owner: "SystemUIServer"),
        w(163, 765, 78, on: false, owner: "Macs Fan Control"),
        w(221, 843, 36, on: false, owner: "GlobalProtect"),
        w(183, 879, 38, on: true, owner: "ChatGPT"),
        w(187, 917, 38, on: true, owner: "ThunderTalk"),
        w(114, 989, 56, on: true, owner: "WeChat"),
        w(136, 1157, 92, on: true, owner: "Itsycal"),
        w(149, 1369, 1, on: true, owner: "Bartender 5"),          // 1 pt marker
        w(29, 1435, 63, on: true, owner: "Control Center"),
        w(500, 10, 400, on: true, owner: "Finder", layer: 0, height: 300), // ordinary window
    ]

    func items() -> [MenuBarItem] {
        recorded.filter { Geometry.isStatusItem($0) }.map {
            MenuBarItem(windowID: $0.windowID, pid: $0.pid, app: $0.ownerName,
                        identifier: $0.windowID == 29 ? "com.apple.menuextra.clock" : nil,
                        frame: $0.frame, isOnScreen: $0.isOnScreen,
                        state: Geometry.state(frame: $0.frame, isOnScreen: $0.isOnScreen, displays: [display]))
        }
    }

    func testFiltersDividersMarkersAndOrdinaryWindows() {
        let ids = Set(recorded.filter { Geometry.isStatusItem($0) }.map(\.windowID))
        XCTAssertFalse(ids.contains(147), "5000 pt divider")
        XCTAssertFalse(ids.contains(149), "1 pt marker")
        XCTAssertFalse(ids.contains(143), "zero-size placeholder")
        XCTAssertFalse(ids.contains(500), "normal window")
        XCTAssertEqual(ids.count, 13)
    }

    func testExcludesOwnProcess() {
        XCTAssertFalse(Geometry.isStatusItem(w(1, 900, 30, on: true, pid: 42), ownPID: 42))
    }

    func testStates() {
        let byID = Dictionary(uniqueKeysWithValues: items().map { ($0.windowID, $0.state) })
        XCTAssertEqual(byID[85], .hidden, "pushed far off-screen")
        XCTAssertEqual(byID[8649], .hidden, "parked at x=0, not drawn")
        XCTAssertEqual(byID[91], .behindNotch, "partly under the notch")
        XCTAssertEqual(byID[163], .behindNotch)
        XCTAssertEqual(byID[221], .hidden, "right of the notch but macOS does not draw it")
        XCTAssertEqual(byID[183], .visible)
        XCTAssertEqual(byID[29], .visible)
    }

    func testOnScreenItemOverlappingNotchCountsAsBehindIt() {
        let s = Geometry.state(frame: CGRect(x: 820, y: 0, width: 30, height: 33), isOnScreen: true, displays: [display])
        XCTAssertEqual(s, .behindNotch)
    }

    func testItemOnAnotherDisplayRow() {
        let external = DisplayGeometry(frame: CGRect(x: 1496, y: -300, width: 2560, height: 1440), menuBarHeight: 25, notch: nil, name: "LG")
        let s = Geometry.state(frame: CGRect(x: 3000, y: -300, width: 30, height: 25), isOnScreen: true, displays: [display, external])
        XCTAssertEqual(s, .visible)
    }

    func testInsertionTargetLandsRightOfNotch() throws {
        let all = items()
        let limit = Geometry.leftLimit(on: display, appMenuMaxX: 540) // app menus end left of the notch
        XCTAssertEqual(limit, 863, "macOS leaves the first few points right of the notch undrawn")
        let keel = try XCTUnwrap(all.first { $0.windowID == 91 })
        let target = try XCTUnwrap(Geometry.insertionTarget(forWidth: keel.frame.width, items: all, on: display, limit: limit, excluding: 91))
        // ChatGPT at 879: 879 - 34 = 845 sits in the dead zone (GlobalProtect at 843 is undrawn in this very recording).
        XCTAssertEqual(target.windowID, 187)
        XCTAssertGreaterThanOrEqual(target.frame.minX - keel.frame.width, limit)
    }

    func testWideItemSkipsToFurtherTarget() throws {
        let all = items()
        let fan = try XCTUnwrap(all.first { $0.windowID == 163 }) // 78 pt wide
        let target = try XCTUnwrap(Geometry.insertionTarget(forWidth: fan.frame.width, items: all, on: display, limit: 863, excluding: 163))
        XCTAssertEqual(target.windowID, 114, "879 - 78 and 917 - 78 land in the dead zone, so WeChat (989) is used")
    }

    func testLongAppMenusPushTheLimitRight() {
        XCTAssertEqual(Geometry.leftLimit(on: display, appMenuMaxX: 1000), 1004)
        let target = Geometry.insertionTarget(forWidth: 38, items: items(), on: display, limit: 1004, excluding: nil)
        XCTAssertEqual(target?.windowID, 136, "Itsycal at 1157 is the first with room")
    }

    func testClockIsNeverATarget() {
        let onlyClock = items().filter { $0.windowID == 29 }
        XCTAssertNil(Geometry.insertionTarget(forWidth: 30, items: onlyClock, on: display, limit: 832))
    }

    func testNoRoomReturnsNil() {
        XCTAssertNil(Geometry.insertionTarget(forWidth: 2000, items: items(), on: display, limit: 832))
    }

    func testReturnDestinationIsRightNeighbour() throws {
        let all = items()
        let keel = try XCTUnwrap(all.first { $0.windowID == 91 })
        XCTAssertEqual(Geometry.returnDestination(for: keel, in: all), .leftOf(70))
        let clock = try XCTUnwrap(all.first { $0.windowID == 29 })
        XCTAssertEqual(Geometry.returnDestination(for: clock, in: all), .rightOf(136))
    }

    func testPanelOrderPutsUnreachableFirstInBarOrder() {
        let (hidden, visible) = Geometry.panelOrder(items())
        XCTAssertEqual(hidden.map(\.windowID), [148, 85, 97, 8649, 91, 70, 163, 221])
        XCTAssertEqual(visible.map(\.windowID), [183, 187, 114, 136, 29])
    }

    func testNotchRectFromAuxiliaryAreas() throws {
        // Values AppKit reported on the recorded machine.
        let screen = CGRect(x: 0, y: 0, width: 1496, height: 967)
        let notch = try XCTUnwrap(Geometry.notchRect(screenFrame: screen, topLeft: CGRect(x: 0, y: 939, width: 668, height: 28),
                                                     topRight: CGRect(x: 828, y: 939, width: 668, height: 28), safeTop: 28))
        XCTAssertEqual(notch, CGRect(x: 668, y: 939, width: 160, height: 28))
        XCTAssertEqual(Geometry.cgRect(fromAppKit: notch, primaryHeight: 967), CGRect(x: 668, y: 0, width: 160, height: 28))
    }

    func testNotchRectOnSecondaryScreenWithLocalAreas() throws {
        let screen = CGRect(x: 2560, y: 0, width: 1512, height: 982)
        let notch = try XCTUnwrap(Geometry.notchRect(screenFrame: screen, topLeft: CGRect(x: 0, y: 950, width: 676, height: 32),
                                                     topRight: CGRect(x: 836, y: 950, width: 676, height: 32), safeTop: 32))
        XCTAssertEqual(notch.minX, 3236)
        XCTAssertEqual(notch.maxX, 3396)
    }

    func testNoNotch() {
        XCTAssertNil(Geometry.notchRect(screenFrame: .zero, topLeft: nil, topRight: nil, safeTop: 0))
    }

    func testLuminance() {
        XCTAssertNil(Geometry.meanOpaqueLuminance(rgba: [0, 0, 0, 0, 0, 0, 0, 0]))
        XCTAssertEqual(Geometry.meanOpaqueLuminance(rgba: [255, 255, 255, 255, 0, 0, 0, 0])!, 1, accuracy: 0.001)
        XCTAssertEqual(Geometry.meanOpaqueLuminance(rgba: [0, 0, 0, 255])!, 0, accuracy: 0.001)
    }

    func testIdleRecordingIndicatorIsNotAnItem() {
        let records = [
            w(80, 845, 34, on: false, owner: "Keel"),            // undrawn, right of the notch, overlapping nothing
            w(170, 869, 48, on: false, owner: "Control Center"), // the indicator while off, over Spill and EuDic
            w(2905, 879, 38, on: true, owner: "Spill"),
            w(233, 917, 34, on: true, owner: "EuDic"),
        ]
        XCTAssertEqual(Geometry.withoutGhosts(records).map(\.windowID), [80, 2905, 233])
    }
}

final class PressTests: XCTestCase {
    // macOS 27: Spill dragged its own icon out from under the notch, took the press for a click there and opened the
    // panel, which then lay over the menu bar and caught every drag after it.
    func testOnlyAPlainPressOnTheNotchCounts() {
        let notch = CGRect(x: 418, y: 738, width: 188, height: 30), under = CGPoint(x: 580, y: 753)
        XCTAssertTrue(Geometry.isClick(at: under, onNotch: notch, command: false))
        XCTAssertFalse(Geometry.isClick(at: under, onNotch: notch, command: true))
        XCTAssertFalse(Geometry.isClick(at: CGPoint(x: 700, y: 753), onNotch: notch, command: false))
    }

    @MainActor func testAUsersCommandDragIsNotSpillsOwn() {
        let last = ItemDriver.shared.lastSyntheticEvent
        XCTAssertTrue(ItemDriver.shared.isOwnDrag(command: true, now: last.addingTimeInterval(0.1)))
        XCTAssertFalse(ItemDriver.shared.isOwnDrag(command: false, now: last.addingTimeInterval(0.1)))
        XCTAssertFalse(ItemDriver.shared.isOwnDrag(command: true, now: last.addingTimeInterval(5)))
    }
}

final class MonochromeTests: XCTestCase {
    private func pixels(_ colours: [(UInt8, UInt8, UInt8, UInt8)]) -> [UInt8] {
        colours.flatMap { [$0.0, $0.1, $0.2, $0.3] }
    }

    func testWhiteSilhouetteIsMonochrome() {
        XCTAssertTrue(Geometry.isMonochrome(rgba: pixels([(255, 255, 255, 255), (128, 128, 128, 128), (0, 0, 0, 0)])))
    }

    func testColouredIconIsNot() {
        XCTAssertFalse(Geometry.isMonochrome(rgba: pixels([(255, 140, 0, 255), (255, 140, 0, 255), (255, 255, 255, 255)])))
    }

    func testEmptyIsNotMonochrome() {
        XCTAssertFalse(Geometry.isMonochrome(rgba: pixels([(0, 0, 0, 0)])))
    }
}
