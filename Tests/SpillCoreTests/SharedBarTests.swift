import CoreGraphics
import XCTest
@testable import SpillCore

/// The menu bars measured on macOS 26 and 27 (1024 points wide).
final class SharedBarTests: XCTestCase {
    private func slot(_ x: CGFloat, _ w: CGFloat, _ pid: pid_t?) -> SharedBar.Slot { .init(frame: CGRect(x: x, y: 0, width: w, height: 30), pid: pid) }

    func testWithoutMoreEverythingIsShown() {
        let slots = [slot(834, 26, 347), slot(663, 44, 1521), slot(639, 24, 1628), slot(596, 43, 1498)]
        XCTAssertTrue(slots.allSatisfy { SharedBar.isShown($0, in: slots) })
    }

    func testItemsLeftOfMoreAreNotShown() {
        let tucked = slot(272, 43, 1498), divider = slot(315, 316, 1628), kept = slot(663, 44, 1521)
        let slots = [divider, tucked, slot(834, 26, 347), kept, slot(638, 18, nil)]
        XCTAssertFalse(SharedBar.isShown(tucked, in: slots))
        XCTAssertFalse(SharedBar.isShown(divider, in: slots))
        XCTAssertTrue(SharedBar.isShown(kept, in: slots))
    }

    func testMoreOnAnotherDisplayDoesNotCount() {
        let below = SharedBar.Slot(frame: CGRect(x: 638, y: 1080, width: 18, height: 30), pid: nil)
        let item = slot(272, 43, 1498)
        XCTAssertTrue(SharedBar.isShown(item, in: [item, below]))
    }

    func testAnItemIsMatchedToItsOwnSlot() {
        let slots = [slot(663, 44, 1521), slot(708, 44, 1508)]
        XCTAssertEqual(SharedBar.slot(for: CGRect(x: 662, y: 3, width: 46, height: 24), pid: 1521, in: slots), slots[0])
        XCTAssertNil(SharedBar.slot(for: CGRect(x: 662, y: 3, width: 46, height: 24), pid: 1508, in: slots))
        XCTAssertNil(SharedBar.slot(for: CGRect(x: 620, y: 0, width: 0, height: 24), pid: 1628, in: [slot(620, 0, 1628)]))
    }

    func testTheClosedDividerStaysUnderHalfTheDisplay() {
        for width in [1024.0, 1470, 1512, 1728, 1920, 2560] { XCTAssertLessThan(SharedBar.closedDividerLength(displayWidth: width) + 16, width / 2) }
    }

    func testEnoughPiecesToFillEveryDisplay() {
        let setups: [[CGFloat]] = [[1512], [1024], [1920], [1512, 2560], [1470, 3440], [1920, 1920]]
        for widths in setups {
            let pieces = CGFloat(SharedBar.closedDividerPieces(displayWidths: widths))
            XCTAssertGreaterThanOrEqual(pieces * (SharedBar.closedDividerLength(displayWidth: widths.min()!) + 16), widths.max()! - SharedBar.alwaysTaken, "\(widths)")
        }
        XCTAssertEqual(SharedBar.closedDividerPieces(displayWidths: [1512]), 2)
        XCTAssertEqual(SharedBar.closedDividerPieces(displayWidths: []), 1)
        XCTAssertEqual(SharedBar.closedDividerPieces(displayWidths: [1024, 6016]), 5)   // as many as there are
    }

    func testHostedWindowIsFoundByItsPlace() {
        func window(_ id: CGWindowID, _ x: CGFloat, _ w: CGFloat) -> WindowRecord {
            .init(windowID: id, pid: 400, ownerName: "Control Center", frame: CGRect(x: x, y: 0, width: w, height: 30), isOnScreen: true, layer: 25)
        }
        let row = [window(11, 598, 24), window(12, 622, 44), window(13, 666, 44)]
        XCTAssertEqual(Geometry.hostedWindow(at: CGRect(x: 622, y: 0, width: 44, height: 30), in: row), 12)
        XCTAssertNil(Geometry.hostedWindow(at: CGRect(x: 700, y: 0, width: 44, height: 30), in: row))
        XCTAssertNil(Geometry.hostedWindow(at: CGRect(x: 622, y: 0, width: 80, height: 30), in: row))
    }

    private func cut(_ bar: (Int) -> [UInt8], icon: [UInt8]?) -> [UInt8] {
        // 12 x 10, with a 4 x 4 icon in the middle.
        var px: [UInt8] = []
        for y in 0..<10 { for x in 0..<12 { px += (icon != nil && (4..<8).contains(x) && (3..<7).contains(y) ? icon! : bar(x)) + [255] } }
        px.withUnsafeMutableBufferPointer { Geometry.removeBackground($0, width: 12, height: 10) }
        return px
    }

    func testTheBarBehindAnIconIsTakenOut() {
        let light = cut({ _ in [220, 220, 220] }, icon: [0, 0, 0])
        XCTAssertEqual(Array(light[0..<4]), [0, 0, 0, 0])
        XCTAssertEqual(Array(light[(4 * 12 + 5) * 4..<(4 * 12 + 5) * 4 + 4]), [0, 0, 0, 255])
        XCTAssertTrue(Geometry.isMonochrome(rgba: light))
        let dark = cut({ x in [UInt8(20 + x * 4), 40, 90] }, icon: [255, 255, 255])   // a wallpaper showing through
        XCTAssertEqual(dark[3], 0)
        XCTAssertGreaterThan(dark[(4 * 12 + 5) * 4 + 3], 200)
        XCTAssertTrue(Geometry.isMonochrome(rgba: dark))
    }

    func testAColouredIconKeepsItsColour() {
        let px = cut({ _ in [230, 230, 230] }, icon: [220, 40, 30])
        XCTAssertEqual(Array(px[(4 * 12 + 5) * 4..<(4 * 12 + 5) * 4 + 4]), [220, 40, 30, 255])
        XCTAssertFalse(Geometry.isMonochrome(rgba: px))
    }

    func testAnEmptyPieceStaysEmpty() {
        XCTAssertTrue(cut({ _ in [230, 230, 230] }, icon: nil).allSatisfy { $0 == 0 })
    }
}
