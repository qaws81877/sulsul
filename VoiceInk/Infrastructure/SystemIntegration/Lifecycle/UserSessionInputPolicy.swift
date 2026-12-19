import CoreGraphics
import Foundation

/// Defines whether the current macOS user session is safe to receive global shortcuts.
enum UserSessionInputPolicy {
    /// Session changes that can flip the answer. The event tap reads a cached answer, because
    /// querying the session is a synchronous WindowServer round trip that stalls every keystroke
    /// whenever the system is slow to answer.
    enum SessionChange {
        case screenLocked
        case screenUnlocked
        case sessionResignedActive
        case sessionBecameActive
        case systemWoke
    }

    // CGSession has no public constant for this long-standing WindowServer property.
    private static let screenIsLockedKey = "CGSSessionScreenIsLocked"

    static func allowsShortcutHandling(after change: SessionChange, query: () -> Bool) -> Bool {
        switch change {
        case .screenLocked, .sessionResignedActive:
            return false
        case .screenUnlocked:
            return true
        case .sessionBecameActive, .systemWoke:
            return query()
        }
    }

    static var allowsShortcutHandling: Bool {
        guard let properties = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }

        return allowsShortcutHandling(sessionProperties: properties)
    }

    static func allowsShortcutHandling(sessionProperties: [String: Any]) -> Bool {
        guard booleanValue(sessionProperties[kCGSessionOnConsoleKey as String]) == true else {
            return false
        }

        guard booleanValue(sessionProperties[kCGSessionLoginDoneKey as String]) == true else {
            return false
        }

        if booleanValue(sessionProperties[screenIsLockedKey]) == true {
            return false
        }

        return true
    }

    private static func booleanValue(_ value: Any?) -> Bool? {
        if let value = value as? Bool {
            return value
        }

        return (value as? NSNumber)?.boolValue
    }
}
