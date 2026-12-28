import Foundation
import Darwin

/// The system calls behind the stray finder. Everything here reads, except
/// `signal`, which refuses anything it cannot prove is the listed process.
enum StrayScan {

    // MARK: - Per process

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var out = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &out, size) == size ? out : nil
    }

    /// When the process started, or nil if it is gone or not readable.
    static func startSec(of pid: pid_t) -> Int? {
        info(of: pid).map { Int($0.pbi_start_tvsec) }
    }

    static func parseArguments(_ buffer: [UInt8]) -> [String] {
        let head = MemoryLayout<Int32>.size
        guard buffer.count > head else { return [] }
        let argc = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard argc > 0 else { return [] }
        var i = head
        // Skip the executable path and the nulls that pad it.
        while i < buffer.count, buffer[i] != 0 { i += 1 }
        while i < buffer.count, buffer[i] == 0 { i += 1 }
        var args: [String] = []
        while args.count < Int(argc), i < buffer.count {
            let end = buffer[i...].firstIndex(of: 0) ?? buffer.count
            args.append(String(decoding: buffer[i..<end], as: UTF8.self))
            i = end + 1
        }
        return args
    }

    static func arguments(of pid: pid_t) -> [String] { parseArguments(startRecord(of: pid)) }

    /// The path the program was found at, which may be a link.
    static func executable(in buffer: [UInt8]) -> String {
        String(decoding: buffer.dropFirst(MemoryLayout<Int32>.size).prefix { $0 != 0 }, as: UTF8.self)
    }

    /// What the kernel keeps about how a process was started.
    static func startRecord(of pid: pid_t) -> [UInt8] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return [] }
        return Array(buffer.prefix(size))
    }

    private static func folder(of pid: pid_t) -> String? {
        var vnode = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnode, size) == size else { return nil }
        let path = withUnsafeBytes(of: vnode.pvi_cdir.vip_path) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty || path == "/" ? nil : path
    }

    // MARK: - launchd

    /// Pids of everything launchd runs for this login, this user and the
    /// system. Nil when any list cannot be read, and then nothing may be called
    /// a stray.
    static func launchdPIDs() -> Set<pid_t>? {
        guard let session = launchctl(["list"]),
              let user = launchctl(["print", "user/\(getuid())"]),
              let system = launchctl(["print", "system"]) else { return nil }
        let own = Strays.launchdPIDs(fromList: session)
        let daemons = Strays.launchdPIDs(fromDomain: system)
        guard !own.isEmpty, !daemons.isEmpty else { return nil }
        return own.union(daemons).union(Strays.launchdPIDs(fromDomain: user))
    }

    private static func launchctl(_ arguments: [String]) -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        // Closed by hand: where nothing drains an autorelease pool, as in a
        // command line loop, these stay open until no more can be.
        try? pipe.fileHandleForReading.close()
        guard task.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Scan

    /// Arguments and folders are only read for processes that could qualify:
    /// orphans of this user, and their descendants.
    static func strays(samples: [pid_t: ProcSample], keep: Set<String> = [], now: Date = Date()) -> [Stray]? {
        guard let managed = launchdPIDs() else { return nil }
        let uid = getuid()
        var children: [pid_t: [pid_t]] = [:]
        for (pid, s) in samples { children[s.ppid, default: []].append(pid) }

        var wanted: Set<pid_t> = []
        for (pid, s) in samples where s.ppid == 1 {
            wanted.insert(pid)
            wanted.formUnion(SystemScan.descendants(of: pid, children: children))
        }

        let procs: [StrayProcess] = wanted.compactMap { pid in
            guard let sample = samples[pid], let bsd = info(of: pid), bsd.pbi_uid == uid
            else { return nil }
            let orphan = sample.ppid == 1
            return StrayProcess(
                pid: pid, ppid: sample.ppid, uid: bsd.pbi_uid,
                startSec: Int(bsd.pbi_start_tvsec), path: sample.path,
                args: orphan ? arguments(of: pid) : [],
                folder: orphan ? folder(of: pid) : nil,
                hasTTY: bsd.e_tdev != UInt32.max && bsd.e_tdev != 0,
                launchdManaged: managed.contains(pid))
        }
        var rss: [pid_t: UInt64] = [:]
        for p in procs { rss[p.pid] = samples[p.pid]?.rssBytes ?? 0 }
        return Strays.build(procs, rss: rss, uid: uid, now: now, keep: keep)
    }

    // MARK: - Signalling

    /// Sends `sig` only if `pid` still started when the listed process did, so
    /// a number the system has handed to something else is left alone.
    @discardableResult
    static func signal(_ pid: pid_t, startSec expected: Int, _ sig: Int32) -> Bool {
        guard pid > 1, pid != getpid(), startSec(of: pid) == expected else { return false }
        return kill(pid, sig) == 0
    }
}
