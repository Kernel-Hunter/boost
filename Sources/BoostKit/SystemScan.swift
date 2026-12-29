import AppKit
import Darwin

enum SystemScan {

    // MARK: - Process table

    /// Samples the process table natively. The previous implementation shelled out
    /// to `ps`, which cost ~111 ms per refresh; this costs ~4 ms, because it makes
    /// the same kernel calls without a fork/exec and caches what cannot change.
    ///
    /// Note: `ps` is setuid root and can read RSS for every process. We run as you,
    /// so memory for root-owned daemons is unreadable and reported as unknown
    /// rather than as zero. Those are all processes you could not signal anyway.
    ///
    /// It carries state across calls (the path cache and the previous CPU
    /// counters that make a percentage possible) and is read from the main
    /// thread as well as the background, so a lock lets one in at a time.
    final class Sampler: @unchecked Sendable {
        static let shared = Sampler()
        /// The stray finder's own, so its scans do not shorten the interval
        /// the CPU figures on the Memory tab are measured over.
        static let strays = Sampler()

        /// CPU times come in Mach units, which are nanoseconds only on Intel.
        private let nanosPerTick: Double = {
            var t = mach_timebase_info_data_t()
            mach_timebase_info(&t)
            return Double(t.numer) / Double(max(t.denom, 1))
        }()

        private var pathCache: [pid_t: (start: Int, path: String)] = [:]
        private var prevCPU: [pid_t: UInt64] = [:]
        private var prevStamp = Date()
        private var lastPercent: [pid_t: Double] = [:]
        private let lock = NSLock()

        private func allProcesses() -> [kinfo_proc] {
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
            for _ in 0..<4 {
                var size = 0
                guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
                let capacity = size / MemoryLayout<kinfo_proc>.stride + 32   // headroom: procs can spawn between the two calls
                var buf = [kinfo_proc](repeating: kinfo_proc(), count: capacity)
                var used = capacity * MemoryLayout<kinfo_proc>.stride
                if sysctl(&mib, 4, &buf, &used, nil, 0) == 0 {
                    return Array(buf.prefix(used / MemoryLayout<kinfo_proc>.stride))
                }
                if errno != ENOMEM { return [] }
            }
            return []
        }

        func sample() -> [pid_t: ProcSample] {
            lock.lock()
            defer { lock.unlock() }
            let procs = allProcesses()
            let now = Date()
            let elapsed = max(now.timeIntervalSince(prevStamp), 0.001)
            // Over a few milliseconds the figures are chance: keep the last ones.
            let early = elapsed < 0.4 && !prevCPU.isEmpty
            if !early { prevStamp = now }

            var out: [pid_t: ProcSample] = [:]
            out.reserveCapacity(procs.count)
            var cpuNow: [pid_t: UInt64] = [:]
            cpuNow.reserveCapacity(procs.count)
            var pathBuf = [CChar](repeating: 0, count: 4096)

            for proc in procs {
                let pid = proc.kp_proc.p_pid
                guard pid > 0 else { continue }
                let startSec = Int(proc.kp_proc.p_starttime.tv_sec)

                // A process's executable path never changes, so look it up once.
                // Keyed on start time as well, so a recycled pid can't inherit it.
                let path: String
                if let hit = pathCache[pid], hit.start == startSec {
                    path = hit.path
                } else {
                    let n = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
                    // proc_pidpath returns the length it wrote, so decode
                    // exactly that rather than scanning for a terminator.
                    path = n > 0 ? String(decoding: pathBuf[..<Int(n)].map { UInt8(bitPattern: $0) },
                                          as: UTF8.self)
                                 : withUnsafePointer(to: proc.kp_proc.p_comm) {
                                       $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) {
                                           String(cString: $0)
                                       }
                                   }
                    pathCache[pid] = (startSec, path)
                }

                var rss: UInt64 = 0
                var known = false
                var ri = rusage_info_v4()
                let ok = withUnsafeMutablePointer(to: &ri) { ptr in
                    ptr.withMemoryRebound(to: Optional<UnsafeMutableRawPointer>.self, capacity: 1) {
                        proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                    }
                }
                var cpuPct = 0.0
                if ok == 0 {
                    // The footprint, as Activity Monitor shows it. Resident size
                    // drops compressed pages, so an idle process looks tiny.
                    rss = ri.ri_phys_footprint
                    known = true
                    let total = ri.ri_user_time &+ ri.ri_system_time      // Mach units, cumulative
                    cpuNow[pid] = total
                    if early {
                        cpuPct = lastPercent[pid] ?? 0
                    } else if let was = prevCPU[pid], total >= was {
                        cpuPct = Double(total - was) * nanosPerTick / (elapsed * 1_000_000_000) * 100
                    }
                }

                out[pid] = ProcSample(
                    pid: pid,
                    ppid: proc.kp_eproc.e_ppid,
                    rssBytes: rss,
                    rssKnown: known,
                    cpu: cpuPct,
                    stopped: proc.kp_proc.p_stat == SSTOP,
                    path: path
                )
            }

            if !early {
                prevCPU = cpuNow                              // dead pids drop out on their own
                lastPercent = out.mapValues(\.cpu)
            }
            if pathCache.count > procs.count * 2 {            // keep the cache from growing forever
                pathCache = pathCache.filter { out[$0.key] != nil }
            }
            return out
        }
    }

    static func sampleProcesses() -> [pid_t: ProcSample] { Sampler.shared.sample() }

    /// Every descendant of `root`, so an Electron app's dozen helpers count as one thing.
    ///
    /// Tracks what it has already walked. A parent chain is a tree in principle
    /// and a cycle is not supposed to be expressible, but pid reuse can produce
    /// one: a process's parent exits, the number is handed out again, and the
    /// new holder is a child of the original. We resample every two seconds, so
    /// a window that small is reached eventually. Without this set that costs an
    /// unbounded loop appending forever — on an app whose entire job is
    /// reclaiming memory, the failure would be exhausting it.
    ///
    /// `stopAt` holds pids that own a row of their own, such as another running
    /// app launched from inside this one's tree. Those and everything under them
    /// are left out, so no process counts toward two rows.
    static func descendants(of root: pid_t, children: [pid_t: [pid_t]],
                            stopAt: Set<pid_t> = []) -> [pid_t] {
        var found: [pid_t] = []
        var seen: Set<pid_t> = [root]
        var queue = children[root] ?? []
        while let next = queue.popLast() {
            guard seen.insert(next).inserted else { continue }
            if stopAt.contains(next) { continue }
            found.append(next)
            queue.append(contentsOf: children[next] ?? [])
        }
        return found
    }

    // MARK: - Building the item list

    /// What AppKit knows about a running app, copied so the list can be put
    /// together away from the main thread.
    struct RunningApp: Sendable {
        let pid: pid_t
        let name: String?
        let bundleID: String?
        let bundle: String?
        let executable: String?
        let hasWindows: Bool
    }

    /// Asking each app can take a while, and NSRunningApplication may be asked
    /// from any thread. Only the list itself comes from the main one.
    static func describe(_ apps: [NSRunningApplication]) -> [RunningApp] {
        apps.compactMap { app in
            guard app.processIdentifier > 0, !app.isTerminated else { return nil }
            return RunningApp(pid: app.processIdentifier, name: app.localizedName, bundleID: app.bundleIdentifier,
                              bundle: app.bundleURL?.path, executable: app.executableURL?.path,
                              hasWindows: app.activationPolicy == .regular)
        }
    }

    @MainActor
    static func buildItems() -> [Item] { buildItems(running: describe(NSWorkspace.shared.runningApplications)) }

    /// Takes longer than a frame lasts, so while figures only tick on it runs
    /// in the background. See `Engine.refreshQuietly`.
    static func buildItems(running: [RunningApp], procs: [pid_t: ProcSample] = sampleProcesses()) -> [Item] {
        var children: [pid_t: [pid_t]] = [:]
        for (pid, s) in procs { children[s.ppid, default: []].append(pid) }

        var items: [Item] = []
        var claimed = Set<pid_t>()

        // --- 1. Real applications and agents, via NSWorkspace (gives us icons + polite quit)
        var byName: [String: Int] = [:]   // localizedName -> index in `items`

        // WebKit farms out rendering to XPC processes parented to launchd, named
        // "<App> Web Content" / "Networking" / "Graphics and Media". Fold them into
        // their owner instead of listing them as mystery entries.
        let helperSuffixes = [" Web Content", " Networking", " Graphics and Media"]
        var deferredHelpers: [(owner: String, app: RunningApp)] = []
        let ownRows = Set(running.map(\.pid))

        for app in running {
            let name = shownName(app.name, path: app.bundle ?? app.executable)
            if let suffix = helperSuffixes.first(where: { name.hasSuffix($0) }) {
                deferredHelpers.append((String(name.dropLast(suffix.count)), app))
                continue
            }

            let pid = app.pid
            let bundleID = app.bundleID
            let path = app.bundle ?? procs[pid]?.path ?? ""
            let isApple = Guard.isSystemPath(path)

            let category: Category
            if Guard.isProtected(id: bundleID ?? path, name: name) {
                category = .system
            } else if app.hasWindows {
                category = .app          // it has windows; you opened it, you can close it
            } else {
                category = isApple ? .system : .agent
            }

            var pids = [pid] + descendants(of: pid, children: children, stopAt: ownRows)
            pids = pids.filter { procs[$0] != nil }
            claimed.formUnion(pids)

            items.append(Item(
                baseID: bundleID ?? path,
                id: bundleID ?? path,
                name: name,
                category: category,
                isAppleSoftware: isApple,
                pids: pids,
                rssBytes: pids.reduce(0) { $0 + (procs[$1]?.rssBytes ?? 0) },
                rssKnown: pids.contains { procs[$0]?.rssKnown ?? false },
                cpu: pids.reduce(0) { $0 + (procs[$1]?.cpu ?? 0) },
                isPaused: pids.allSatisfy { procs[$0]?.stopped ?? false } && !pids.isEmpty,
                bundlePath: path.isEmpty ? nil : path,
                runningAppPID: pid
            ))
            byName[name] = items.count - 1
        }

        for (owner, helper) in deferredHelpers {
            let hpids = ([helper.pid]
                + descendants(of: helper.pid, children: children))
                .filter { procs[$0] != nil }
            claimed.formUnion(hpids)
            let bytes = hpids.reduce(0) { $0 + (procs[$1]?.rssBytes ?? 0) }
            let cpu = hpids.reduce(0) { $0 + (procs[$1]?.cpu ?? 0) }

            if let idx = byName[owner] {
                items[idx].pids.append(contentsOf: hpids)
                items[idx].rssBytes += bytes
                items[idx].cpu += cpu
            } else if !hpids.isEmpty {
                // Owner has gone; show it rather than hide the memory.
                let bid = helper.bundleID ?? (helper.name ?? "helper")
                items.append(Item(
                    baseID: bid, id: bid,
                    name: shownName(helper.name, path: helper.bundle ?? owner),
                    category: .system,
                    isAppleSoftware: true,
                    pids: hpids, rssBytes: bytes,
                    rssKnown: hpids.contains { procs[$0]?.rssKnown ?? false }, cpu: cpu,
                    isPaused: hpids.allSatisfy { procs[$0]?.stopped ?? false },
                    bundlePath: helper.bundle, runningAppPID: helper.pid))
            }
        }

        // --- 2. Widget extensions (.appex) — these never appear in runningApplications
        for (pid, s) in procs where !claimed.contains(pid) && s.path.contains(".appex/") {
            guard let range = s.path.range(of: ".appex") else { continue }
            let appexPath = String(s.path[..<range.upperBound])
            let widgetName = ((appexPath as NSString).lastPathComponent as NSString)
                .deletingPathExtension
            let pids = [pid] + descendants(of: pid, children: children)
            claimed.formUnion(pids)

            items.append(Item(
                baseID: appexPath,
                id: appexPath,
                name: prettifyWidget(widgetName),
                category: .widget,
                isAppleSoftware: Guard.isSystemPath(s.path),
                pids: pids,
                rssBytes: pids.reduce(0) { $0 + (procs[$1]?.rssBytes ?? 0) },
                rssKnown: pids.contains { procs[$0]?.rssKnown ?? false },
                cpu: pids.reduce(0) { $0 + (procs[$1]?.cpu ?? 0) },
                isPaused: pids.allSatisfy { procs[$0]?.stopped ?? false },
                bundlePath: containingApp(of: appexPath),
                runningAppPID: nil
            ))
        }

        // --- 3. Everything still running that isn't an app, an agent
        // NSWorkspace knows about, or a widget: launchd, syslogd, cfprefsd,
        // distnoted, mdworker, third-party background daemons — the actual
        // "macOS internals" the System category and "Show system processes"
        // are supposed to reveal. Without this step almost nothing ever
        // reaches that category, because steps 1 and 2 only see what AppKit
        // considers an application; the toggle existed but had close to
        // nothing behind it to show.
        //
        // Listed one row per process rather than grouped by parent the way
        // an app's helpers are: nearly every process on the system is
        // eventually a descendant of launchd (pid 1), so grouping by parent
        // here would collapse the whole machine into one giant "launchd"
        // row instead of the per-process list this is meant to be.
        //
        // Always Category.system, never .agent, regardless of whether the
        // executable is Apple's — defaultSelectable never auto-ticks
        // .system, so an unfamiliar third-party daemon can't end up
        // pre-selected for Close just because someone turned this toggle on.
        for (pid, s) in procs where !claimed.contains(pid) {
            claimed.insert(pid)
            let name = s.path.isEmpty ? "pid \(pid)" : (s.path as NSString).lastPathComponent
            let baseID = s.path.isEmpty ? "pid:\(pid)" : s.path
            items.append(Item(
                baseID: baseID,
                id: baseID,
                name: name,
                category: .system,
                isAppleSoftware: Guard.isSystemPath(s.path),
                pids: [pid],
                rssBytes: s.rssBytes,
                rssKnown: s.rssKnown,
                cpu: s.cpu,
                isPaused: s.stopped,
                bundlePath: nil,
                runningAppPID: nil
            ))
        }

        // Any baseID shared by more than one live item gets the pid appended —
        // every member of the group, so the result doesn't depend on sort order.
        var counts: [String: Int] = [:]
        for item in items { counts[item.baseID, default: 0] += 1 }
        for i in items.indices where counts[items[i].baseID]! > 1 {
            items[i].id = "\(items[i].baseID)#\(items[i].pids.first ?? 0)"
        }

        return items.sorted {
            $0.rssBytes == $1.rssBytes
                ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                : $0.rssBytes > $1.rssBytes
        }
    }

    /// "CalendarWidgetExtension" -> "Calendar Widget"
    static func prettifyWidget(_ raw: String) -> String {
        var s = raw
        if s.contains("."), let tail = s.split(separator: ".").last { s = String(tail) }
        for junk in ["Extension", "Secure", "Intents"] where s.hasSuffix(junk) && s.count > junk.count {
            s = String(s.dropLast(junk.count))
        }
        let chars = Array(s)
        var spaced = ""
        for (i, ch) in chars.enumerated() {
            if i > 0, ch.isUppercase, !chars[i - 1].isUppercase { spaced.append(" ") }
            spaced.append(ch)
        }
        return spaced.trimmingCharacters(in: .whitespaces)
    }

    /// /Applications/Foo.app/Contents/PlugIns/Bar.appex -> /Applications/Foo.app (for the icon)
    static func containingApp(of appexPath: String) -> String? {
        guard let r = appexPath.range(of: ".app/") else { return nil }
        return String(appexPath[..<r.upperBound]).dropLast().description
    }

    // MARK: - Memory

    /// Page counts to bytes, the way Activity Monitor adds them up: app memory
    /// is the anonymous pages that cannot be thrown away, cached files are the
    /// file-backed and purgeable ones.
    static func memStats(total: UInt64, page: UInt64, free: UInt64, speculative: UInt64,
                         wired: UInt64, compressor: UInt64, internalPages: UInt64,
                         external: UInt64, purgeable: UInt64) -> MemStats {
        var m = MemStats()
        m.total = total
        m.free = (free - min(speculative, free)) * page
        m.wired = wired * page
        m.compressed = compressor * page
        m.cached = (external + purgeable) * page
        m.used = (internalPages - min(purgeable, internalPages)) * page + m.wired + m.compressed
        return m
    }

    /// Same reading, named so the off-main-actor reclaim loop can call it
    /// without pretending it is UI work.
    static func memoryNonIsolated() -> MemStats { memory() }

    /// See `MemStats.kernelLevel`.
    static func kernelPressureLevel() -> Int32? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? level : nil
    }

    static func memory() -> MemStats {
        var m = MemStats()
        m.total = ProcessInfo.processInfo.physicalMemory

        var vmStats = vm_statistics64()
        var count = UInt32(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return m }

        // vm_kernel_page_size is an imported mutable global, which Swift 6
        // will not vouch for. host_page_size is the supported way to ask.
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else { return m }
        let page = UInt64(pageSize)
        m = memStats(total: m.total, page: page,
                     free: UInt64(vmStats.free_count), speculative: UInt64(vmStats.speculative_count),
                     wired: UInt64(vmStats.wire_count), compressor: UInt64(vmStats.compressor_page_count),
                     internalPages: UInt64(vmStats.internal_page_count),
                     external: UInt64(vmStats.external_page_count),
                     purgeable: UInt64(vmStats.purgeable_count))

        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 {
            m.swapUsed = usage.xsu_used
        }
        m.kernelLevel = kernelPressureLevel()
        return m
    }
}

/// How long all cores together were busy and idle, in the kernel's own ticks.
/// It counts everything, also what macOS runs as root and will not show per app.
struct CPUTicks: Equatable {
    var busy: UInt32
    var idle: UInt32

    static func now() -> CPUTicks? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = load.cpu_ticks   // user, system, idle, nice
        return CPUTicks(busy: t.0 &+ t.1 &+ t.3, idle: t.2)
    }

    /// The counters wrap around, so the difference does too.
    static func share(from: CPUTicks, to: CPUTicks) -> Double? {
        let busy = Double(to.busy &- from.busy), idle = Double(to.idle &- from.idle)
        return busy + idle > 0 ? busy / (busy + idle) : nil
    }
}

/// Share of all cores in use since it was last asked.
public struct ProcessorMeter {
    private var last: CPUTicks?
    public init() {}
    public mutating func share() -> Double? {
        guard let now = CPUTicks.now() else { return nil }
        defer { last = now }
        return last.flatMap { CPUTicks.share(from: $0, to: now) }
    }
}

extension SystemScan {
    /// Some system apps give an empty name, or one of invisible characters only.
    static func shownName(_ given: String?, path: String?) -> String {
        let seen = (given ?? "").unicodeScalars.contains { !$0.properties.isWhitespace && !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .control }
        if let given, seen { return given }
        let file = ((path ?? "") as NSString).lastPathComponent as NSString
        return file.length == 0 ? "Unknown" : file.deletingPathExtension
    }
}
