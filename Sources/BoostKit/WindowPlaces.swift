import AppKit

/// Whether an app has a window the Accessibility API does not list: one on
/// another desktop, or in full screen. Ending such an app because it "has no
/// windows" would lose what is in it.
///
/// A closed window that an app keeps in memory belongs to no desktop, so it does
/// not count. Which desktop a window is on comes from a system function without
/// a public name. Should it ever go away, the answer is always yes, and nothing
/// is ended.
@MainActor
enum WindowPlaces {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SpacesOf = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias Displays = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let calls: (connection: Connection, spaces: SpacesOf, displays: Displays)? = {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let a = dlsym(lib, "CGSMainConnectionID"), let b = dlsym(lib, "CGSCopySpacesForWindows"),
              let c = dlsym(lib, "CGSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(a, to: Connection.self), unsafeBitCast(b, to: SpacesOf.self), unsafeBitCast(c, to: Displays.self))
    }()

    /// The desktops on screen now, one for each display.
    static func current() -> Set<Int>? {
        guard let calls, let displays = calls.displays(calls.connection())?.takeRetainedValue() as? [[String: Any]] else { return nil }
        let ids = displays.compactMap { ($0["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int }
        return ids.isEmpty ? nil : Set(ids)
    }

    nonisolated static func isOpen(spaces: [Int], onScreen: Bool, current: Set<Int>) -> Bool {
        onScreen || (!spaces.isEmpty && current.isDisjoint(with: spaces))
    }

    static func hasWindow(_ pid: pid_t) -> Bool {
        guard let calls, let current = current(),
              let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return true }
        return all.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == pid, window[kCGWindowLayer as String] as? Int == 0,
                  let id = window[kCGWindowNumber as String] as? Int else { return false }
            guard let spaces = calls.spaces(calls.connection(), 7, [id] as CFArray)?.takeRetainedValue() as? [Int] else { return true }
            return isOpen(spaces: spaces, onScreen: window[kCGWindowIsOnscreen as String] as? Bool ?? false, current: current)
        }
    }
}
