import CoreGraphics
import XCTest
@testable import SpillCore

/// A menu bar that lives in memory: items either side of a divider, on a display with or without a notch. It does what
/// the app does with each step of the plan.
private struct Bar {
    struct Item { var id: CGWindowID; var name: String; var behind: Bool }
    var items: [Item]
    var stored: [String: Placement] = [:]
    var notched = true
    var closed: Bool? = nil          // nil: no divider yet
    var iconVisible = true
    var lastVisible: Set<String> = []
    var released: Set<CGWindowID> = []
    var nextID: CGWindowID = 100
    /// macOS 27: what is out of sight is listed at places on top of the closed divider.
    var placesKnown = true
    var seen: Set<CGWindowID> = []

    func out(_ item: Item) -> Bool { item.behind && closed == true }

    var look: Reconcile.Look {
        let list = items.enumerated().map { i, item in
            let x: CGFloat = out(item) ? (placesKnown ? CGFloat(-4500 - 40 * i) : CGFloat(533 + 44 * i)) : CGFloat(900 + 40 * i)
            return MenuBarItem(windowID: item.id, pid: 1, app: item.name, bundleID: item.name, identifier: nil,
                               frame: CGRect(x: item.behind && !out(item) ? CGFloat(700 - 40 * i) : x, y: 0, width: 38, height: 33),
                               isOnScreen: !out(item), state: out(item) ? .hidden : .visible)
        }
        let divider: Reconcile.Divider = switch closed {
        case nil: .missing
        case true?: .closed(placesKnown ? CGRect(x: -4400, y: 0, width: 5016, height: 33) : CGRect(x: 305, y: 0, width: 560, height: 33))
        case false?: .open(CGRect(x: 850, y: 0, width: 8, height: 33))
        }
        return Reconcile.Look(items: list, stored: stored, notched: notched, divider: divider, iconVisible: iconVisible, lastVisible: lastVisible, released: released, placesKnown: placesKnown, seen: seen)
    }

    func key(_ item: Item) -> String { look.items.first { $0.windowID == item.id }!.key }
    func keptOut(_ item: Item) -> Bool { Arrangement.keptOut(stored[key(item)], notched: notched) }

    mutating func apply(_ step: Reconcile.Step) {
        switch step {
        case .placeIcon: iconVisible = true
        case .release:
            released.formUnion(items.map(\.id))
            closed = false
            for i in items.indices { items[i].behind = false }
        case .untuck(let id):
            for i in items.indices where items[i].id == id { items[i].behind = false }
        case .tuck(let ids):
            for i in items.indices where ids.contains(items[i].id) || keptOut(items[i]) { items[i].behind = true }
            closed = true
        }
    }

    /// What the app does on every trigger; how many looks it took until there was nothing left to do.
    mutating func settle() -> Int? {
        for round in 0..<4 {
            if notched { released = [] }
            let plan = Reconcile.plan(look)
            if plan.isEmpty { return round }
            plan.forEach { apply($0) }
            lastVisible = Set(items.filter { !out($0) }.map { key($0) })
            seen = Set(items.map(\.id))
        }
        return nil
    }
}

/// Displays, apps and choices change in any order, thousands of times. After each change the menu bar must come to rest,
/// with everything where the user put it, and the same look must always give the same plan.
final class AnyOrderTests: XCTestCase {
    func testAnyOrderOfEventsEndsWhereTheUserPutThings() {
        for seed in UInt64(1)...300 {
            var rng = SeededRandom(seed: seed), bar = Bar(items: (1...6).map { .init(id: CGWindowID($0), name: "app\($0)", behind: false) }), story: [String] = []
            bar.placesKnown = seed % 2 == 0
            for _ in 0..<40 {
                let i = Int.random(in: 0..<max(1, bar.items.count), using: &rng)
                switch Int.random(in: 0..<7, using: &rng) {
                case 0: bar.notched.toggle(); story.append(bar.notched ? "display unplugged" : "display plugged in")
                case 1 where !bar.items.isEmpty:   // an app restarts: a new window, wherever macOS likes
                    bar.items[i].id = bar.nextID; bar.nextID += 1
                    bar.items[i].behind = bar.closed == true && Bool.random(using: &rng)
                    story.append("\(bar.items[i].name) restarts")
                case 2 where bar.items.count > 1: story.append("\(bar.items[i].name) quits"); bar.lastVisible.remove(bar.key(bar.items[i])); bar.items.remove(at: i)
                case 3 where bar.items.count < 30:
                    bar.items.append(.init(id: bar.nextID, name: "new\(bar.nextID)", behind: false)); bar.nextID += 1; story.append("a new app")
                case 4 where !bar.items.isEmpty:   // the user picks a place; the app moves that item at once
                    let place = [Placement.menuBar, .spill, .hidden].randomElement(using: &rng)!, item = bar.items[i]
                    bar.released = Reconcile.released(bar.released, choosing: bar.look.items.first { $0.windowID == item.id }!, was: bar.stored[bar.key(item)])
                    bar.stored[bar.key(item)] = place
                    if place == .menuBar { bar.items[i].behind = false }
                    story.append("\(item.name) to \(place)")
                case 5: bar.iconVisible = false; story.append("the icon is swallowed")
                case 6 where bar.closed == true: bar.closed = false; story.append("a move failed, the divider is open")
                default: continue
                }
                let look = bar.look
                XCTAssertEqual(Reconcile.plan(look), Reconcile.plan(look))
                guard bar.settle() != nil else { return XCTFail("seed \(seed) never comes to rest: \(story.suffix(8)), still \(Reconcile.plan(bar.look))") }
                XCTAssertTrue(bar.iconVisible)
                for item in bar.items {
                    let place = bar.stored[bar.key(item)]
                    if bar.keptOut(item), !bar.out(item) { return XCTFail("seed \(seed): \(item.name) should be out of sight: \(story.suffix(8))") }
                    if place == .menuBar || (!bar.notched && place != .hidden), bar.out(item), bar.lastVisible.contains(bar.key(item)) || !bar.notched {
                        return XCTFail("seed \(seed): \(item.name) should be in the menu bar: \(story.suffix(8))")
                    }
                }
            }
        }
    }
}
