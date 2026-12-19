import CoreGraphics
import XCTest
@testable import VoiceInk

final class UserSessionInputPolicyTests: XCTestCase {
    func testLockAndSwitchAwayBlockShortcutsWithoutQueryingTheSession() {
        for change in [UserSessionInputPolicy.SessionChange.screenLocked, .sessionResignedActive] {
            var queried = false
            let allows = UserSessionInputPolicy.allowsShortcutHandling(after: change) {
                queried = true
                return true
            }
            XCTAssertFalse(allows, "\(change)")
            XCTAssertFalse(queried, "\(change)")
        }
    }

    func testUnlockAllowsShortcutsWithoutQueryingTheSession() {
        var queried = false
        let allows = UserSessionInputPolicy.allowsShortcutHandling(after: .screenUnlocked) {
            queried = true
            return false
        }
        XCTAssertTrue(allows)
        XCTAssertFalse(queried)
    }

    func testReturningOrWakingFollowsTheSessionQuery() {
        for change in [UserSessionInputPolicy.SessionChange.sessionBecameActive, .systemWoke] {
            XCTAssertTrue(UserSessionInputPolicy.allowsShortcutHandling(after: change) { true }, "\(change)")
            XCTAssertFalse(UserSessionInputPolicy.allowsShortcutHandling(after: change) { false }, "\(change)")
        }
    }

    func testLockedOrInactiveSessionPropertiesBlockShortcuts() {
        let active: [String: Any] = [
            kCGSessionOnConsoleKey as String: true,
            kCGSessionLoginDoneKey as String: true,
        ]
        XCTAssertTrue(UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: active))

        var locked = active
        locked["CGSSessionScreenIsLocked"] = true
        XCTAssertFalse(UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: locked))

        var offConsole = active
        offConsole[kCGSessionOnConsoleKey as String] = false
        XCTAssertFalse(UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: offConsole))
    }
}
