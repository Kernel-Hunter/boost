import Foundation
import Darwin

/// How much disk space a folder really holds, which is what removing it gives
/// back.
///
/// Reads whole directories with `getattrlistbulk`, several side by side, so a
/// cache of a million files takes seconds and next to no memory. The
/// `FileManager` enumerator this replaced made an object per file and kept them
/// all until the scan ended: over a gigabyte, in an app about saving memory.
///
/// Hidden files count. A file with several hard links, or copies that share
/// their blocks (Finder's Duplicate, package managers that clone into a
/// project), counts once, and only when every holder is inside what is being
/// measured: while one is left elsewhere, removing the rest frees nothing.
/// Links are never followed and other disks never entered.
enum FolderSize {

    /// Shared space met so far. Use one across several calls to measure them as
    /// a whole.
    final class LinkSet: @unchecked Sendable {
        enum Kind { case hardLink, clone }
        private struct Key: Hashable { let kind: Kind, device: Int32, id: UInt64 }
        private var met: [Key: UInt32] = [:]
        private let lock = NSLock()
        /// Counts shared space the first time it is met, wherever else it is.
        private let once: Bool

        init(once: Bool = false) { self.once = once }

        /// True when this is the last of `holders`, so the space is really freed.
        func completes(_ kind: Kind, device: Int32, id: UInt64, holders: UInt32) -> Bool {
            lock.withLock {
                let key = Key(kind: kind, device: device, id: id)
                let count = (met[key] ?? 0) + 1
                met[key] = count
                return count == (once ? 1 : holders)
            }
        }
    }

    /// Most of the time goes on waiting for the disk, but a scan is background
    /// work and must leave cores for whatever the person is doing.
    private static let workers = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))

    struct Measure {
        var bytes: UInt64 = 0
        /// The newest change to anything inside, folders included.
        var newestModified: Date?
        var cancelled = false
    }

    /// The size and age of a folder. Links count as in `bytes`.
    static func measure(_ url: URL, isCancelled: @Sendable () -> Bool = { false }) -> Measure {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return Measure() }
        return withoutActuallyEscaping(isCancelled) { isCancelled in
            let walk = Walk(root: url.path, device: info.st_dev, links: LinkSet(), skip: { _ in false },
                            isCancelled: isCancelled)
            DispatchQueue.concurrentPerform(iterations: workers) { _ in walk.work() }
            func date(_ seconds: Int) -> Date? {
                seconds > 0 ? Date(timeIntervalSince1970: TimeInterval(seconds)) : nil
            }
            return Measure(bytes: walk.total,
                           newestModified: date(max(walk.modified, info.st_mtimespec.tv_sec)),
                           cancelled: walk.stopped)
        }
    }

    /// `skip` is asked about each folder before it is opened.
    static func bytes(of url: URL, links: LinkSet = LinkSet(),
                      skip: @escaping @Sendable (String) -> Bool = { _ in false }) -> UInt64 {
        let path = url.path
        var info = stat()
        guard lstat(path, &info) == 0, !skip(path) else { return 0 }
        guard info.st_mode & S_IFMT == S_IFDIR else {
            guard info.st_mode & S_IFMT == S_IFREG else { return 0 }
            guard info.st_nlink <= 1 || links.completes(.hardLink, device: info.st_dev, id: info.st_ino,
                                                        holders: UInt32(info.st_nlink)) else { return 0 }
            if let copy = clone(path), copy.holders > 1,
               !links.completes(.clone, device: info.st_dev, id: copy.id, holders: copy.holders) { return 0 }
            return UInt64(max(0, info.st_blocks)) * 512
        }
        let walk = Walk(root: path, device: info.st_dev, links: links, skip: skip)
        DispatchQueue.concurrentPerform(iterations: workers) { _ in walk.work() }
        return walk.total
    }

    /// The blocks a file shares with copies of it, when it shares them all.
    private static func clone(_ path: String) -> (id: UInt64, holders: UInt32)? {
        var wanted = attributes
        var buffer = [UInt64](repeating: 0, count: 256)
        let size = buffer.count * 8
        return buffer.withUnsafeMutableBytes { bytes in
            guard getattrlist(path, &wanted, bytes.baseAddress!, size, UInt32(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED)) == 0 else { return nil }
            let item = Entry(UnsafeRawPointer(bytes.baseAddress!))
            return item.flags & UInt64(EF_SHARES_ALL_BLOCKS) != 0 ? (item.cloneID, item.clones) : nil
        }
    }

    /// The same for every name or copy of one file's contents, and nil for a
    /// file that is the only one. Two with the same key hold their space once.
    static func sharedKey(_ url: URL) -> String? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        if let copy = clone(url.path), copy.holders > 1 { return "clone \(info.st_dev) \(copy.id)" }
        return info.st_nlink > 1 ? "link \(info.st_dev) \(info.st_ino)" : nil
    }

    private static var attributes: attrlist {
        var wanted = attrlist()
        wanted.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        wanted.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
            | attrgroup_t(bitPattern: ATTR_CMN_NAME | ATTR_CMN_OBJTYPE | ATTR_CMN_MODTIME
                                         | ATTR_CMN_FILEID)
        wanted.fileattr = attrgroup_t(bitPattern: ATTR_FILE_LINKCOUNT | ATTR_FILE_ALLOCSIZE)
        wanted.forkattr = attrgroup_t(bitPattern: ATTR_CMNEXT_CLONEID | ATTR_CMNEXT_EXT_FLAGS
                                         | ATTR_CMNEXT_CLONE_REFCNT)
        return wanted
    }

    private final class Walk: @unchecked Sendable {
        private let device: dev_t
        private let links: LinkSet
        private let skip: @Sendable (String) -> Bool
        private let isCancelled: @Sendable () -> Bool
        private let condition = NSCondition()
        private var pending: [String]
        private var active = 0
        private(set) var total: UInt64 = 0
        private(set) var modified = 0
        private(set) var stopped = false

        init(root: String, device: dev_t, links: LinkSet, skip: @escaping @Sendable (String) -> Bool,
             isCancelled: @escaping @Sendable () -> Bool = { false }) {
            self.isCancelled = isCancelled
            self.pending = [root]
            self.device = device
            self.links = links
            self.skip = skip
        }

        /// Takes folders until there are none left and nobody can add more.
        func work() {
            let size = 128 * 1024
            let buffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
            defer { buffer.deallocate() }
            while true {
                condition.lock()
                while pending.isEmpty && active > 0 { condition.wait() }
                guard let folder = pending.popLast() else {
                    condition.broadcast()
                    condition.unlock()
                    return
                }
                active += 1
                condition.unlock()

                let found = isCancelled() ? nil : read(folder, buffer, size)

                condition.lock()
                if let found {
                    total += found.bytes
                    modified = max(modified, found.modified)
                    pending.append(contentsOf: found.folders)
                } else {
                    stopped = true
                    pending.removeAll()
                }
                active -= 1
                condition.broadcast()
                condition.unlock()
            }
        }

        private struct Found {
            var bytes: UInt64 = 0
            var modified = 0
            var folders: [String] = []
        }

        /// One folder's own files, and the folders inside it.
        private func read(_ folder: String, _ buffer: UnsafeMutableRawPointer, _ size: Int) -> Found {
            let fd = open(folder, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { return Found() }
            defer { close(fd) }
            var here = stat()
            guard fstat(fd, &here) == 0, here.st_dev == device else { return Found() }

            var wanted = FolderSize.attributes
            var found = Found()
            while true {
                let count = getattrlistbulk(fd, &wanted, buffer, size, UInt64(FSOPT_ATTR_CMN_EXTENDED))
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { break }
                var entry = UnsafeRawPointer(buffer)
                for _ in 0..<count {
                    let length = Int(entry.loadUnaligned(as: UInt32.self))
                    let item = Entry(entry)
                    if item.type != VLNK.rawValue { found.modified = max(found.modified, item.modified) }
                    if item.type == VDIR.rawValue {
                        let path = folder + "/" + item.name
                        if !skip(path) { found.folders.append(path) }
                    } else if item.type == VREG.rawValue, frees(item) {
                        found.bytes += item.allocated
                    }
                    entry += length
                }
            }
            return found
        }

        private func frees(_ item: Entry) -> Bool {
            if item.linkCount > 1,
               !links.completes(.hardLink, device: device, id: item.file, holders: item.linkCount) { return false }
            guard item.flags & UInt64(EF_SHARES_ALL_BLOCKS) != 0, item.clones > 1 else { return true }
            return links.completes(.clone, device: device, id: item.cloneID, holders: item.clones)
        }
    }

    /// One record as the kernel packs it: only the attributes it says it
    /// returned are there, in the order of their bits.
    private struct Entry {
        var name = ""
        var type: UInt32 = 0
        var modified = 0
        var file: UInt64 = 0
        var linkCount: UInt32 = 1
        var allocated: UInt64 = 0
        var cloneID: UInt64 = 0
        var flags: UInt64 = 0
        var clones: UInt32 = 0

        init(_ start: UnsafeRawPointer) {
            var p = start + 4
            let returned = p.loadUnaligned(as: attribute_set_t.self)
            p += MemoryLayout<attribute_set_t>.size
            func has(_ set: attrgroup_t, _ bit: Int32) -> Bool { set & attrgroup_t(bitPattern: bit) != 0 }
            func take<T>(_: T.Type) -> T {
                defer { p += MemoryLayout<T>.size }
                return p.loadUnaligned(as: T.self)
            }
            if has(returned.commonattr, ATTR_CMN_NAME) {
                let base = p
                let ref = take(attrreference_t.self)
                name = String(cString: (base + Int(ref.attr_dataoffset)).assumingMemoryBound(to: CChar.self))
            }
            if has(returned.commonattr, ATTR_CMN_OBJTYPE) { type = take(UInt32.self) }
            if has(returned.commonattr, ATTR_CMN_MODTIME) { modified = take(timespec.self).tv_sec }
            if has(returned.commonattr, ATTR_CMN_FILEID) { file = take(UInt64.self) }
            if has(returned.fileattr, ATTR_FILE_LINKCOUNT) { linkCount = take(UInt32.self) }
            if has(returned.fileattr, ATTR_FILE_ALLOCSIZE) { allocated = UInt64(max(0, take(Int64.self))) }
            if has(returned.forkattr, ATTR_CMNEXT_CLONEID) { cloneID = take(UInt64.self) }
            if has(returned.forkattr, ATTR_CMNEXT_EXT_FLAGS) { flags = take(UInt64.self) }
            if has(returned.forkattr, ATTR_CMNEXT_CLONE_REFCNT) { clones = take(UInt32.self) }
        }
    }
}
