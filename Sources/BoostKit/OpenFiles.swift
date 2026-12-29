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
    /// The program behind each path.
    private var holders: [String: String] = [:]
    private var known = true

    static let none = OpenFiles(paths: [])
    /// Could not find out, so nothing may be taken for unused.
    static let unknown = OpenFiles(paths: [], known: false)

    /// Programs started in the last ten minutes. A tool at work may be about to
    /// open files it has not touched yet.
    private(set) var recent: Set<String> = []

    /// Every program running now. A build reads and writes its cache in short
    /// bursts, so between them nothing in it is open.
    private(set) var programs: Set<String> = []

    /// Node programs that hide which script they run, by the name they gave
    /// themselves, with when each started. Nil when nobody looked.
    private(set) var renamed: [String: Date]?

    static func renamed(_ programs: [String: Date]) -> OpenFiles {
        var files = OpenFiles.running(["node"])
        files.renamed = programs
        return files
    }

    static func running(_ names: Set<String>) -> OpenFiles {
        var files = OpenFiles.none
        files.programs = names
        return files
    }

    static func holding(_ files: [String: String]) -> OpenFiles {
        OpenFiles(paths: files.keys.sorted(), holders: files)
    }

    /// The same files, as if every tool had been running for a while. For tests,
    /// which must not depend on what this Mac started ten minutes ago.
    var settled: OpenFiles {
        var files = self
        files.recent = []
        return files
    }

    static func justStarted(_ names: Set<String>) -> OpenFiles {
        var files = OpenFiles.none
        files.recent = names
        return files
    }

    /// True when `path`, or anything in it, is open.
    func isUsed(_ path: String) -> Bool { use(of: path) != nil }

    /// The program that has `path`, or something in it, open.
    func holder(of path: String) -> String? {
        use(of: path).map { holders[$0] ?? "another program" }
    }

    /// The system reports real paths, so those are what to look for.
    func real(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }

    /// The open file that makes it so.
    func use(of path: String) -> String? {
        guard known else { return "unknown" }
        let path = real(path)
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

    private static func add(_ paths: [String], of name: String, to found: inout [String: String]) {
        for path in paths where !path.isEmpty && found[path] == nil { found[path] = name }
    }

    private static func name(_ pid: pid_t) -> String {
        var buffer = [UInt8](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "another program" }
        return plainName(String(decoding: buffer.prefix(Int(length)), as: UTF8.self))
    }

    /// "Comet Helper (Renderer)" is Comet to the person using it.
    static func plainName(_ name: String) -> String {
        guard let helper = name.range(of: " Helper"), helper.lowerBound > name.startIndex else { return name }
        return String(name[..<helper.lowerBound])
    }

    /// What a program was told to run. A Python or Node tool reads its files
    /// as it needs them and holds none open, so its folder shows only here. The
    /// environment is left out: a setting that names a cache is not use of it.
    private static func start(_ pid: pid_t, scripts: inout Set<String>) -> [String] {
        let buffer = StrayScan.startRecord(of: pid)
        // "python /…/pre-commit run" is pre-commit, whatever the process is called.
        for word in StrayScan.parseArguments(buffer).prefix(2) { scripts.insert((word as NSString).lastPathComponent) }
        // The path it was found at comes first. A virtualenv's python is started
        // by its bare name, and its real file is far away.
        return paths(in: [StrayScan.executable(in: buffer)] + StrayScan.parseArguments(buffer)).flatMap { [$0, spelledOut($0)] }
    }

    /// The npx folders named anywhere in how a program was started. Whatever
    /// npx starts has its folder in PATH, and passes that on, so here the
    /// environment does tell.
    static func npxFolders(in record: [UInt8]) -> [String] {
        let marker = "/.npm/_npx/"
        guard record.count > marker.utf8.count, record.contains(UInt8(ascii: "_")) else { return [] }
        let text = String(decoding: record.map { $0 == 0 ? 10 : $0 }, as: UTF8.self)
        guard text.contains(marker) else { return [] }
        let words = text.split { "\n:= \"'".contains($0) }.map(String.init)
        return Array(Set(words.compactMap { word in
            guard word.hasPrefix("/"), let found = word.range(of: marker) else { return nil }
            let name = word[found.upperBound...].prefix { $0 != "/" }
            return name.isEmpty ? nil : String(word[..<found.upperBound]) + name
        }))
    }

    /// The name a Node program goes by when it does not say what it runs: a
    /// server that set its own title, or npm and npx themselves.
    static func title(executable: String, arguments: [String]) -> String? {
        guard (executable as NSString).lastPathComponent == "node", let first = arguments.first else { return nil }
        let words = arguments.prefix(2).map { ($0 as NSString).lastPathComponent }
        let starter = words.count > 1 && ["npm", "npx", "npm-cli.js", "npx-cli.js"].contains(words[1])
        return words[0] != "node" || first.contains(" ") || starter ? arguments.joined(separator: " ") : nil
    }

    /// The full paths among some arguments, `--option=/path` included.
    static func paths(in arguments: [String]) -> [String] {
        arguments.compactMap { word in
            if word.hasPrefix("/") { return word }
            guard word.hasPrefix("-"), let equals = word.firstIndex(of: "=") else { return nil }
            let value = word[word.index(after: equals)...]
            return value.hasPrefix("/") ? String(value) : nil
        }
    }

    /// The same path with links in its folder followed. The last part stays as
    /// it is: a virtualenv's python is a link to one far away.
    private static func spelledOut(_ path: String) -> String {
        let whole = path as NSString
        guard let real = realpath(whole.deletingLastPathComponent, nil) else { return path }
        defer { free(real) }
        return (String(cString: real) as NSString).appendingPathComponent(whole.lastPathComponent)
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
        var found: [String: String] = [:]
        var recent: Set<String> = [], programs: Set<String> = [], renamed: [String: Date] = [:]
        let justNow = Int(Date().timeIntervalSince1970) - 600
        let one = Int32(MemoryLayout<proc_fdinfo>.stride)
        for pid in pids.prefix(Int(count)) {
            let name = name(pid)
            programs.insert(name)
            if let started = StrayScan.startSec(of: pid), started > justNow { recent.insert(name) }
            add(mapped(pid), of: name, to: &found)
            add(start(pid, scripts: &programs), of: name, to: &found)
            let record = StrayScan.startRecord(of: pid), folders = npxFolders(in: record)
            add(folders.map(spelledOut), of: name, to: &found)
            if folders.isEmpty, let title = title(executable: StrayScan.executable(in: record), arguments: StrayScan.parseArguments(record)) {
                let started = StrayScan.startSec(of: pid).map { Date(timeIntervalSince1970: Double($0)) } ?? .distantPast
                renamed[title] = min(renamed[title] ?? started, started)
            }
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
                add([Self.path(&info.pvip)], of: name, to: &found)
            }
        }
        var files = OpenFiles(paths: found.keys.sorted(), holders: found, recent: recent, programs: programs)
        files.renamed = renamed
        return files
    }
}
