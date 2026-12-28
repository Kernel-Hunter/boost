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

    static let none = OpenFiles(paths: [])
    private init(paths: [String]) { self.paths = paths }

    /// True when `path`, or anything in it, is open.
    func isUsed(_ path: String) -> Bool {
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
        return first(from: path) == path || first(from: path + "/")?.hasPrefix(path + "/") == true
    }

    /// Reads the open files of every process this user may inspect.
    static func now() -> OpenFiles {
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return .none }
        var found = Set<String>()
        let one = Int32(MemoryLayout<proc_fdinfo>.stride)
        for pid in pids.prefix(Int(count)) {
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
                let path = withUnsafeBytes(of: &info.pvip.vip_path) { raw in
                    String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
                }
                if !path.isEmpty { found.insert(path) }
            }
        }
        return OpenFiles(paths: found.sorted())
    }
}
