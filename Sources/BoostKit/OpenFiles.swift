import Foundation
import Darwin

/// Which files other programs have open right now.
///
/// An app that is closed can still have a tool at work: a build, an install, a
/// download. Taking its cache away mid-run breaks it, so a folder with anything
/// open inside is left alone. Covers your own processes, which are the ones
/// that write to your caches.
struct OpenFiles: Sendable {
    private let paths: [String]          // sorted

    private var known = true

    static let none = OpenFiles(paths: [])
    /// Could not find out, so nothing may be taken for unused.
    static let unknown = OpenFiles(paths: [], known: false)

    /// True when `path`, or anything in it, is open.
    func isUsed(_ path: String) -> Bool { use(of: path) != nil }

    /// The open file that makes it so.
    func use(of path: String) -> String? {
        guard known else { return "unknown" }
        // The system reports real paths, so look for the real one.
        var path = path
        if let real = realpath(path, nil) {
            path = String(cString: real)
            free(real)
        }
        // Everything inside a folder sorts directly after "folder/".
        func first(from key: String) -> String? {
            var low = 0, high = paths.count
            while low < high {
                let mid = (low + high) / 2
                if paths[mid] < key { low = mid + 1 } else { high = mid }
            }
            return low < paths.count ? paths[low] : nil
        }
        if first(from: path) == path { return path }
        return first(from: path + "/").flatMap { $0.hasPrefix(path + "/") ? $0 : nil }
    }

    private static func add(_ paths: [String], to found: inout Set<String>) {
        for path in paths where !path.isEmpty { found.insert(path) }
    }

    private static func path(_ info: inout vnode_info_path) -> String {
        withUnsafeBytes(of: &info.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// What a process runs from without holding it open: its program, its
    /// libraries and other mapped files, and the folder it works in.
    private static func mapped(_ pid: pid_t) -> [String] {
        var out: [String] = []
        var folders = proc_vnodepathinfo()
        let folderSize = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &folders, folderSize) == folderSize else { return [] }
        out.append(path(&folders.pvi_cdir))

        // Answers with the next region that is backed by a file, so this is
        // one call per mapped file rather than one per region.
        let nextFileRegion: Int32 = 22      // PROC_PIDREGIONPATHINFO2
        var address: UInt64 = 0
        var region = proc_regionwithpathinfo()
        let size = Int32(MemoryLayout<proc_regionwithpathinfo>.size)
        while proc_pidinfo(pid, nextFileRegion, address, &region, size) == size {
            out.append(path(&region.prp_vip))
            let next = region.prp_prinfo.pri_address + region.prp_prinfo.pri_size
            guard next > address else { break }
            address = next
        }
        return out
    }

    /// Reads the open files of every process this user may inspect.
    static func now() -> OpenFiles {
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return .unknown }
        var found = Set<String>()
        let one = Int32(MemoryLayout<proc_fdinfo>.stride)
        for pid in pids.prefix(Int(count)) {
            add(mapped(pid), to: &found)
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard size > 0 else { continue }
            // Room for a few opened since the size was asked for.
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size / one) + 16)
            let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count) * one)
            guard got > 0 else { continue }
            for fd in fds.prefix(Int(got / one)) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var info = vnode_fdinfowithpath()
                let length = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, length) == length else { continue }
                add([Self.path(&info.pvip)], to: &found)
            }
        }
        return OpenFiles(paths: found.sorted())
    }
}
