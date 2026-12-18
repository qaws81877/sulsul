// Window lookup and guarded clicks for the Sulsul Dev main window.
//
//   window <pid>            prints "<windowId> <x> <y> <w> <h>" (global points) of the pid's largest on-screen window
//   click <pid> <x> <y>     posts a left click at a global point, only while <pid> is the frontmost app
//   trusted                 prints whether this process may post events (Accessibility)
//   screen                  prints whether this process may capture windows (Screen Recording)
import AppKit
import ApplicationServices

func fail(_ message: String, _ code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("window: \(message)\n".utf8))
    exit(code)
}

func mainWindow(of pid: pid_t) -> (id: Int, rect: CGRect)? {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return nil }
    return list.compactMap { info -> (Int, CGRect)? in
        guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
            (info[kCGWindowLayer as String] as? Int) == 0,
            let id = info[kCGWindowNumber as String] as? Int,
            let bounds = info[kCGWindowBounds as String] as? NSDictionary,
            let rect = CGRect(dictionaryRepresentation: bounds)
        else { return nil }
        return (id, rect)
    }
    .max { $0.1.width * $0.1.height < $1.1.width * $1.1.height }
}

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "window":
    guard args.count == 3, let pid = pid_t(args[2]) else { fail("usage: window <pid>", 2) }
    guard let window = mainWindow(of: pid) else { fail("no on-screen window for pid \(pid)") }
    let r = window.rect
    print(window.id, Int(r.minX), Int(r.minY), Int(r.width), Int(r.height))
case "click":
    guard args.count == 5, let pid = pid_t(args[2]), let x = Double(args[3]), let y = Double(args[4]) else {
        fail("usage: click <pid> <x> <y>", 2)
    }
    guard AXIsProcessTrusted() else { fail("this process lacks Accessibility; clicks would be dropped") }
    for _ in 0..<20 where NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
        NSRunningApplication(processIdentifier: pid)?.activate()
        usleep(100_000)
    }
    let front = NSWorkspace.shared.frontmostApplication
    guard front?.processIdentifier == pid else {
        fail("frontmost is \(front?.localizedName ?? "nothing") (pid \(front?.processIdentifier ?? -1)), not \(pid); not clicking", 3)
    }
    let point = CGPoint(x: x, y: y)
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        usleep(60_000)
    }
    print("clicked \(Int(x)),\(Int(y)) in pid \(pid)")
case "trusted":
    print(AXIsProcessTrusted())
case "screen":
    print(CGPreflightScreenCaptureAccess())
default:
    fail("usage: window <pid> | click <pid> <x> <y> | trusted | screen", 2)
}
