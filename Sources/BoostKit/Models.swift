import AppKit

// MARK: - Raw process sample

struct ProcSample: Sendable {
    let pid: pid_t
    let ppid: pid_t
    let rssBytes: UInt64
    let rssKnown: Bool     // false for root-owned processes we may not inspect
    let cpu: Double
    let stopped: Bool      // p_stat == SSTOP — suspended by SIGSTOP
    let path: String
}

// MARK: - Grouping

enum Category: Int, CaseIterable, Identifiable {
    case app, agent, widget, system
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .app:    return "Apps"
        case .agent:  return "Menu Bar & Background"
        case .widget: return "Widgets"
        case .system: return "System"
        }
    }
    var symbol: String {
        switch self {
        case .app:    return "macwindow"
        case .agent:  return "menubar.rectangle"
        case .widget: return "square.grid.2x2"
        case .system: return "gearshape.2"
        }
    }
    var blurb: String {
        switch self {
        case .app:    return "Apps with windows"
        case .agent:  return "No windows, still running"
        case .widget: return "Desktop and Notification Centre widgets"
        case .system: return "macOS internals. Leave these alone unless you know why"
        }
    }
}

// MARK: - Sorting

/// How the process list within each category is ordered. Size-descending was
/// the only option before this — fixed at the point items were built, with
/// no way to ask for anything else.
enum SortOption: String, CaseIterable, Identifiable {
    case size, name, cpu
    var id: String { rawValue }
    var title: String {
        switch self {
        case .size: return "Memory"
        case .name: return "Name"
        case .cpu:  return "CPU"
        }
    }
    var symbol: String {
        switch self {
        case .size: return "memorychip"
        case .name: return "textformat"
        case .cpu:  return "cpu"
        }
    }
}

// MARK: - A thing the user can act on

struct Item: Identifiable, Equatable, Sendable {
    /// Stable across launches — bundle id, or executable path. Used for the keep list.
    let baseID: String
    /// Unique per row. Equals baseID unless several live processes share it
    /// (three `python` helpers, four QuickLook services…), in which case the pid
    /// is appended. Duplicate Identifiable ids break ForEach and make one tick
    /// select every twin, so this must be unique.
    var id: String
    var name: String
    var category: Category
    var isAppleSoftware: Bool
    var pids: [pid_t]           // every process this item owns, root first
    var rssBytes: UInt64
    var rssKnown: Bool
    var cpu: Double
    var isPaused: Bool
    var bundlePath: String?
    var runningAppPID: pid_t?   // set when NSRunningApplication can terminate it politely

    /// Never quit or pause these — the Mac's UI is built out of them.
    var isProtected: Bool { Guard.isProtected(id: baseID, name: name) }

    var processCount: Int { pids.count }

    static func == (a: Item, b: Item) -> Bool {
        a.id == b.id && a.pids == b.pids && a.rssBytes == b.rssBytes
            && a.isPaused == b.isPaused && abs(a.cpu - b.cpu) < 0.05
    }
}

// MARK: - Safety

enum Guard {
    /// Quitting or suspending any of these takes the desktop down with it.
    /// This list is absolute: it is not overridable from the UI.
    private static let bundleIDs: Set<String> = [
        "com.apple.WindowManager", "com.apple.dock", "com.apple.dock.extra",
        "com.apple.finder", "com.apple.systemuiserver", "com.apple.controlcenter",
        "com.apple.notificationcenterui", "com.apple.loginwindow", "com.apple.talagent",
        "com.apple.systemevents", "com.apple.wallpaper.agent", "com.apple.Spotlight",
        "com.apple.coreservices.uiagent", "com.apple.universalcontrol",
        "com.apple.AccessibilityUIServer", "com.apple.UserNotificationCenter",
        "com.apple.security.Keychain-Circle-Notification", "com.apple.LocalAuthentication.UIAgent",
        "boost.local.app", "boost.local.pro",
    ]

    private static let execNames: Set<String> = [
        "WindowServer", "launchd", "kernel_task", "loginwindow", "coreaudiod",
        "logind", "UserEventAgent", "cfprefsd", "distnoted", "opendirectoryd",
        "securityd", "syslogd", "notifyd", "diskarbitrationd", "configd",
        "powerd", "hidd", "Dock", "Finder", "SystemUIServer", "Boost", "Boost Pro",
    ]

    static func isProtected(id: String, name: String) -> Bool {
        if bundleIDs.contains(id) { return true }
        let leaf = (id as NSString).lastPathComponent
        if execNames.contains(leaf) || execNames.contains(name) { return true }
        return false
    }

    /// Anything shipped inside the OS is hidden by default and never auto-selected.
    static func isSystemPath(_ path: String) -> Bool {
        path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/sbin/")
            || path.hasPrefix("/bin/") || path.hasPrefix("/Library/Apple/")
    }
}

// MARK: - Memory

struct MemStats {
    var total: UInt64 = 0
    var used: UInt64 = 0          // app + wired + compressed, as Activity Monitor
    var cached: UInt64 = 0        // file-backed + purgeable, given up on demand
    var free: UInt64 = 0
    var compressed: UInt64 = 0
    var wired: UInt64 = 0
    var swapUsed: UInt64 = 0

    /// Fraction of RAM genuinely spoken for. This is the number worth watching.
    var pressure: Double {
        guard total > 0 else { return 0 }
        return min(1.0, Double(used) / Double(total))
    }

    /// What in this reading cannot be true, with the figures, or nil. Generous,
    /// because the kernel counts some pages twice for a moment.
    var odd: String? {
        guard total > 0 else { return nil }
        let what = free > total ? "More free than there is" : used > total + total / 20 ? "More in use than there is"
            : wired + compressed > total ? "Wired and compressed are more than the whole"
            : used + cached + free > total + total / 4 ? "The parts are more than the whole" : nil
        return what.map {
            "\($0). Total \(fmtBytes(total)), used \(fmtBytes(used)), cached \(fmtBytes(cached)), free \(fmtBytes(free)), "
                + "compressed \(fmtBytes(compressed)), wired \(fmtBytes(wired))"
        }
    }

    /// The kernel's own verdict: 1 normal, 2 warning, 4 critical. It is what
    /// Activity Monitor colours its graph by, and it weighs how fast memory can
    /// be found, not how much is in use. Nil when it could not be read.
    var kernelLevel: Int32?

    enum Level { case easy, moderate, tight }
    /// Swap does not decide this. macOS moves idle pages out while there is
    /// room to spare and leaves them there for days, so swap in use says what
    /// happened once, not that anything is wrong now.
    var level: Level {
        switch kernelLevel {
        case 1:  return .easy
        case 2:  return .moderate
        case 4:  return .tight
        default: return pressure > 0.95 ? .tight : pressure > 0.85 ? .moderate : .easy
        }
    }

    var statusText: String {
        switch level {
        case .easy:     return pressure < 0.75 ? "Plenty of headroom" : "Running normally"
        case .moderate: return "Getting busy"
        case .tight:    return "Under pressure"
        }
    }
}

/// Days on the calendar: last night is yesterday, however few hours ago.
func calendarDays(from date: Date, to now: Date) -> Int {
    let c = Calendar.current
    return max(0, c.dateComponents([.day], from: c.startOfDay(for: date), to: c.startOfDay(for: now)).day ?? 0)
}

/// One way of rounding everywhere, or the same share reads 69% here and 70% there.
func percent(_ share: Double) -> Int { Int((share * 100).rounded()) }

/// A size on disk, counted in thousands as Finder and System Settings do, so
/// the figures match. Memory is counted in 1024s, see `fmtBytes`.
public func fmtSize(_ bytes: UInt64) -> String {
    let b = Double(bytes)
    switch b {
    case 1_000_000_000_000...: return String(format: "%.2f TB", b / 1_000_000_000_000)
    case 1_000_000_000...:     return String(format: "%.2f GB", b / 1_000_000_000)
    case 1_000_000...:         return String(format: "%.0f MB", b / 1_000_000)
    case 1_000...:             return String(format: "%.0f KB", b / 1_000)
    default:                   return "\(bytes) B"
    }
}

/// The same without decimals, for free space, which moves all day.
/// What is used, so that used and free as written add up to the total as written.
public func diskUsed(free: UInt64, total: UInt64) -> UInt64 {
    let gb: UInt64 = 1_000_000_000
    guard total >= gb, free >= gb else { return total > free ? total - free : 0 }
    func whole(_ b: UInt64) -> UInt64 { (b + gb / 2) / gb }
    return whole(total) > whole(free) ? (whole(total) - whole(free)) * gb : 0
}

/// The startup disk. `free` is Finder's figure and counts what macOS clears by
/// itself. `used` counts that as used, the way other disk apps do, so the two
/// overlap by `clearable`, and a line says so.
struct DiskRoom: Equatable, Sendable {
    var free: UInt64 = 0, total: UInt64 = 0, clearable: UInt64 = 0

    /// Too little to explain. Then used and free add up as written.
    var clears: Bool { clearable >= 1_000_000_000 }
    var used: UInt64 {
        guard clears, total > free else { return diskUsed(free: free, total: total) }
        return min(total, total - free + clearable)
    }
    var share: Double { total == 0 ? 0 : Double(min(used, total)) / Double(total) }
    var note: String? { clears ? "macOS can free \(fmtDisk(clearable))" : nil }
    var explained: String {
        "\(fmtDisk(used)) used of \(fmtDisk(total)), \(fmtDisk(free)) free"
            + (clears ? ". \(fmtDisk(clearable)) counts as both: macOS frees it by itself when space is needed, so Finder calls it free." : "")
    }
}

public func fmtDisk(_ bytes: UInt64) -> String {
    let gb = Double(bytes) / 1_000_000_000
    if gb < 1 { return fmtSize(bytes) }
    return gb >= 1000 ? String(format: "%.1f TB", gb / 1000) : "\(Int(gb.rounded())) GB"
}

public func fmtBytes(_ b: UInt64) -> String {
    let gb = Double(b) / 1_073_741_824
    if gb >= 1 { return String(format: "%.2f GB", gb) }
    let mb = Double(b) / 1_048_576
    if mb >= 1 { return String(format: "%.0f MB", mb) }
    if b >= 1024 { return String(format: "%.0f KB", Double(b) / 1024) }
    return "\(b) B"
}

/// "<1%" below one percent, rather than either a flat wrong "0%" or a
/// decimal like "0.3%" that reads as an oddly specific number for
/// something this small to matter about. Genuinely below 1% either way —
/// this says so plainly instead of pretending to more precision than a
/// glance at a percentage column is ever going to be trusted for.
/// Takes a share of one core, as the kernel counts it, and shows a share of the
/// whole processor, so the rows add up to what the Processor card says.
func fmtCPU(_ ofOneCore: Double, cores: Int = ProcessInfo.processInfo.activeProcessorCount) -> String {
    let share = ofOneCore / Double(max(1, cores))
    return share < 0.1 ? "<0.1%" : share < 9.95 ? String(format: "%.1f%%", share) : "\(Int(share.rounded()))%"
}
