import ApplicationServices
import Foundation

/// Asks other apps about their windows, through Accessibility. An app answers
/// by itself, so one that is paused or hangs does not answer at all, and macOS
/// then waits six seconds. So nobody asks on the main thread, and nobody waits
/// longer than a second. No answer is nil, which is never the same as no window.
enum OtherWindows {
    private static let queue = DispatchQueue(label: "boost.other-windows", qos: .utility, attributes: .concurrent)
    private static let patience: Float = 1

    static func count(of pid: pid_t) async -> Int? {
        await ask { list(pid)?.count }
    }

    /// True when it says that no window of it is showing. A minimised window is
    /// not showing. An app that does not answer may be showing one.
    static func showsNothing(_ pid: pid_t) async -> Bool {
        await ask {
            guard let windows = list(pid) else { return false }
            return !windows.contains { window in
                var minimised: CFTypeRef?
                AXUIElementSetMessagingTimeout(window, patience)
                AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimised)
                return (minimised as? Bool) != true
            }
        }
    }

    private static func ask<T: Sendable>(_ question: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { done in queue.async { done.resume(returning: question()) } }
    }

    private static func list(_ pid: pid_t) -> [AXUIElement]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, patience)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return nil }
        return value as? [AXUIElement]
    }
}
