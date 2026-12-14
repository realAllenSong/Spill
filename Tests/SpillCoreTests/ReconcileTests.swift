import CoreGraphics
import XCTest
@testable import SpillCore

/// Each test is one situation the Mac can be in. The menu bar is the built-in display of a 16-inch MacBook Pro:
/// notch from x 668 to 828, items right of it from about 863.
final class ReconcileTests: XCTestCase {
    func item(_ id: CGWindowID, _ bundle: String, x: CGFloat, state: ItemState, identifier: String? = nil) -> MenuBarItem {
        MenuBarItem(windowID: id, pid: pid_t(id), app: bundle, bundleID: bundle, identifier: identifier,
                    frame: CGRect(x: x, y: 0, width: 38, height: 33), isOnScreen: state == .visible, state: state)
    }

    let closedDivider = Reconcile.Divider.closed(CGRect(x: -4400, y: 0, width: 5016, height: 33)) // maxX 616
    let clock = MenuBarItem(windowID: 900, pid: 9, app: "Control Center", bundleID: "com.apple.controlcenter",
                            identifier: "com.apple.menuextra.clock", frame: CGRect(x: 1435, y: 0, width: 63, height: 33),
                            isOnScreen: true, state: .visible)

    func look(_ items: [MenuBarItem], _ stored: [String: Placement], notched: Bool = true,
              divider: Reconcile.Divider, iconVisible: Bool = true, lastVisible: Set<String> = []) -> Reconcile.Look {
        Reconcile.Look(items: items + [clock], stored: stored, notched: notched, divider: divider,
                       iconVisible: iconVisible, lastVisible: lastVisible)
    }

    // Everything in place: nothing to do, whatever triggered the look.
    func testSettledMenuBarNeedsNothing() {
        let keel = item(1, "keel", x: -4300, state: .hidden)
        let wechat = item(2, "wechat", x: 900, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([keel, wechat], [keel.key: .spill, wechat.key: .menuBar], divider: closedDivider)), [])
    }

    // Started on an external display, then back on the notch: the tucked items are only covered by the notch and
    // the app menus, there is no divider yet. It must be made and closed.
    func testBackOnTheNotchWithNoDividerTucks() {
        let keel = item(1, "keel", x: 567, state: .hidden)
        let chat = item(2, "chat", x: 747, state: .behindNotch)
        let wechat = item(3, "wechat", x: 900, state: .visible)
        let stored: [String: Placement] = [keel.key: .spill, chat.key: .spill, wechat.key: .menuBar]
        XCTAssertEqual(Reconcile.plan(look([keel, chat, wechat], stored, divider: .missing)), [.tuck([])])
    }

    // A divider restored at its old spot leaves some tucked items on its right, under the notch.
    func testClosedDividerThatMissesItemsUnderTheNotchIsRedone() {
        let fan = item(1, "fan", x: -4300, state: .hidden)
        let keel = item(2, "keel", x: 640, state: .behindNotch)
        let wechat = item(3, "wechat", x: 900, state: .visible)
        let stored: [String: Placement] = [fan.key: .spill, keel.key: .spill, wechat.key: .menuBar]
        XCTAssertEqual(Reconcile.plan(look([fan, keel, wechat], stored, divider: closedDivider)), [.tuck([])])
    }

    // An app restarted and its tucked item came back in view.
    func testTuckedItemBackInViewIsTucked() {
        let keel = item(1, "keel", x: 880, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([keel], [keel.key: .spill], divider: closedDivider)), [.tuck([1])])
    }

    // An app restarted and macOS put its item at the far left, behind the divider, though the user keeps it out.
    func testMenuBarItemBehindTheDividerComesBack() {
        let wechat = item(1, "wechat", x: -4500, state: .hidden)
        let p = look([wechat], [wechat.key: .menuBar], divider: closedDivider, lastVisible: [wechat.key])
        XCTAssertEqual(Reconcile.plan(p), [.untuck(1)])
    }

    // An item that was never in view and is not the user's concern stays where macOS put it.
    func testUnknownItemBehindTheDividerIsLeftAlone() {
        let other = item(1, "other", x: -4500, state: .hidden)
        XCTAssertEqual(Reconcile.plan(look([other], [:], divider: closedDivider)), [])
    }

    // On an external display Spill stands aside: items set to Spill come back, Hidden ones stay hidden.
    func testExternalDisplayBringsSpillItemsBackAndKeepsHiddenOnesHidden() {
        let keel = item(1, "keel", x: -4500, state: .hidden)
        let secret = item(2, "secret", x: -4460, state: .hidden)
        let p = look([keel, secret], [keel.key: .spill, secret.key: .hidden], notched: false, divider: closedDivider)
        XCTAssertEqual(Reconcile.plan(p), [.untuck(1)])
    }

    // On an external display every tucked item comes back, also the ones never set to anything and the ones set
    // to Menu bar that the notch had pushed out; only Hidden stays.
    func testExternalDisplayBringsBackEverythingButHidden() {
        let chat = item(1, "chat", x: -4500, state: .hidden)
        let talk = item(2, "talk", x: -4460, state: .hidden)
        let secret = item(3, "secret", x: -4420, state: .hidden)
        let p = look([chat, talk, secret], [talk.key: .menuBar, secret.key: .hidden], notched: false, divider: closedDivider)
        XCTAssertEqual(Reconcile.plan(p), [.untuck(1), .untuck(2)])
    }

    // On an external display with only Spill items: nothing is tucked, no divider is needed.
    func testExternalDisplayWithOnlySpillItemsNeedsNoDivider() {
        let keel = item(1, "keel", x: 900, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([keel], [keel.key: .spill], notched: false, divider: .missing)), [])
    }

    // Hidden items are tucked on any display, divider or not.
    func testHiddenItemsAreTuckedOnAnExternalDisplayToo() {
        let secret = item(1, "secret", x: 900, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([secret], [secret.key: .hidden], notched: false, divider: .missing)), [.tuck([1])])
    }

    // A divider left open (a move failed) with tucked items: close it again.
    func testOpenDividerWithTuckedItemsIsClosed() {
        let keel = item(1, "keel", x: 640, state: .behindNotch)
        let p = look([keel], [keel.key: .spill], divider: .open(CGRect(x: 600, y: 0, width: 8, height: 33)))
        XCTAssertEqual(Reconcile.plan(p), [.tuck([])])
    }

    // Nothing is meant to be tucked: no divider, nothing to do.
    func testNothingTuckedNeedsNoDivider() {
        let wechat = item(1, "wechat", x: 900, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([wechat], [:], divider: .missing)), [])
    }

    // Spill's own icon pushed under the notch (by the recording indicator, or an item put back): put it back first.
    func testIconOutOfViewIsPlacedFirst() {
        let keel = item(1, "keel", x: 880, state: .visible)
        let p = look([keel], [keel.key: .spill], divider: closedDivider, iconVisible: false)
        XCTAssertEqual(Reconcile.plan(p), [.placeIcon, .tuck([1])])
    }

    // The clock and the recording indicator are never moved, whatever is stored for them.
    func testImmovableItemsAreNeverTuckedOrUntucked() {
        let indicator = item(1, "com.apple.controlcenter", x: 880, state: .visible, identifier: "com.apple.menuextra.audiovideo")
        let p = look([indicator], [indicator.key: .hidden, clock.key: .hidden], divider: closedDivider)
        XCTAssertEqual(Reconcile.plan(p), [])
    }

    // SystemUIServer's items (Siri, Time Machine) are left alone even if an old choice says Spill: dragging one
    // never worked and opened Siri each time.
    func testSystemUIServerItemsAreNeverMoved() {
        let timeMachine = MenuBarItem(windowID: 70, pid: 657, app: "SystemUIServer", bundleID: "com.apple.systemuiserver",
                                      identifier: nil, frame: CGRect(x: 1366, y: 0, width: 38, height: 33),
                                      isOnScreen: true, state: .visible)
        XCTAssertEqual(Reconcile.plan(look([timeMachine], [timeMachine.key: .spill], divider: closedDivider)), [])
    }

    // The same look always gives the same plan, so triggers can fire in any order and any number of times.
    func testPlanIsTheSameForTheSameLook() {
        let keel = item(1, "keel", x: 880, state: .visible)
        let wechat = item(2, "wechat", x: -4500, state: .hidden)
        let p = look([keel, wechat], [keel.key: .spill, wechat.key: .menuBar], divider: closedDivider, lastVisible: [wechat.key])
        XCTAssertEqual(Reconcile.plan(p), Reconcile.plan(p))
        XCTAssertEqual(Reconcile.plan(p), [.untuck(2), .tuck([1])])
    }
}
