import XCTest
@testable import SpillCore

/// Clicking an item or choosing its place while Spill moves others was dropped without a word.
@MainActor
final class TurnsTests: XCTestCase {
    func testWhoeverComesMeanwhileWaitsAndGoesInOrder() async {
        let turns = Turns()
        var order: [Int] = []
        XCTAssertTrue(turns.takeNow())
        let waiting = (1...3).map { n in
            Task { @MainActor in
                let got = await turns.take(within: .seconds(5))
                XCTAssertTrue(got)
                order.append(n)
                try? await Task.sleep(for: .milliseconds(20))
                turns.give()
            }
        }
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(order, [])
        XCTAssertFalse(turns.takeNow())
        turns.give()
        for w in waiting { await w.value }
        XCTAssertEqual(order, [1, 2, 3])
        XCTAssertTrue(turns.takeNow())
    }

    func testGivingUpLeavesNothingBehind() async {
        let turns = Turns()
        XCTAssertTrue(turns.takeNow())
        let late = await turns.take(within: .milliseconds(60))
        XCTAssertFalse(late)
        XCTAssertTrue(turns.isTaken, "still the first one's")
        turns.give()
        XCTAssertTrue(turns.takeNow())
    }
}
