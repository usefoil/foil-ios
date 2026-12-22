import XCTest
@testable import FoilIOS

@MainActor
final class SessionShortcutTests: XCTestCase {
    func testHandoffUsesOriginalTapDeadlineAcrossAppSwitchAndConnectionCheck() throws {
        let shortcut = SessionShortcut()
        let tap = KeyboardMicChannel.SessionRequest(id: UUID(), sent: Date(), manual: true)
        shortcut.accept(tap, now: tap.sent.addingTimeInterval(19))
        let request = try XCTUnwrap(shortcut.pending)
        XCTAssertFalse(request.isFresh(at: tap.sent.addingTimeInterval(20)))
        XCTAssertNil(shortcut.consume(request.id, now: tap.sent.addingTimeInterval(20)))
        shortcut.accept(tap, now: tap.sent.addingTimeInterval(-1))
        XCTAssertNil(shortcut.pending)
        shortcut.accept(tap, now: tap.sent.addingTimeInterval(25))
        XCTAssertNil(shortcut.pending)
    }

    func testOnlyExplicitActionCanStartOnce() throws {
        let shortcut = SessionShortcut()
        XCTAssertFalse(shortcut.request("foilios://keyboard-session"))
        XCTAssertNil(shortcut.pending)
        XCTAssertTrue(shortcut.request(SessionShortcut.action))
        let first = try XCTUnwrap(shortcut.pending)
        XCTAssertTrue(shortcut.request(SessionShortcut.action))
        let second = try XCTUnwrap(shortcut.pending)
        XCTAssertNil(shortcut.consume(first.id))
        XCTAssertEqual(shortcut.consume(second.id), second)
        XCTAssertNil(shortcut.consume(second.id))
    }

    func testBackgroundAndExpiredActivationsCannotReplay() throws {
        let shortcut = SessionShortcut()
        for age in [-1.0, 10.0, 30.0] {
            let now = Date()
            shortcut.request(SessionShortcut.action, now: now)
            let request = try XCTUnwrap(shortcut.pending)
            XCTAssertNil(shortcut.consume(request.id, now: now.addingTimeInterval(age)))
            XCTAssertNil(shortcut.pending)
        }
        shortcut.request(SessionShortcut.action)
        let request = try XCTUnwrap(shortcut.pending)
        shortcut.cancel()
        XCTAssertNil(shortcut.consume(request.id))
    }
}
