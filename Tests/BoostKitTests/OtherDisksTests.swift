import Foundation
import Testing
@testable import BoostKit

private var fm: FileManager { .default }

private func makeDisk() throws -> URL {
    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "boost-disk-\(UUID().uuidString)")
    try fm.createDirectory(at: url, withIntermediateDirectories: true)
    return ProjectScan.canonical(url)
}

@discardableResult
private func put(_ disk: URL, _ path: String, bytes: Int = 200_000, days: Double = 90) throws -> URL {
    let url = disk.appending(path: path)
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(repeating: 1, count: bytes).write(to: url)
    try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-days * 86_400)], ofItemAtPath: url.path)
    return url
}

@Suite("Other disks")
struct OtherDisksTests {

    @Test("Large files anywhere on a chosen disk are found, except in systems, programs and games")
    func largeFiles() throws {
        let disk = try makeDisk(); defer { try? fm.removeItem(at: disk) }
        for path in ["film.mov", "Old/2019/photos.zip", "System/a.bin", "Users/somebody/b.bin", "Windows/c.bin", "SteamLibrary/d.pak", "Tool.app/Contents/e.bin"] {
            try put(disk, path)
        }
        let roots = LargeFileRoots(deep: [], disks: [disk])
        let found = LargeFileScan.scan(roots: roots, minBytes: 100_000).items
        #expect(Set(found.map(\.name)) == ["film.mov", "photos.zip"])
        for item in found { #expect(LargeFileScan.verify(item, roots: roots) == .ok) }
        // Switched off since the scan: nothing there may move any more.
        #expect(LargeFileScan.verify(found[0], roots: LargeFileRoots(deep: [])) != .ok)
        let system = LargeFileItem(url: disk.appending(path: "System/a.bin"), bytes: 200_000, lastAccessed: nil, lastModified: nil)
        #expect(LargeFileScan.verify(system, roots: roots) != .ok)
    }

    @Test("A full disk takes nothing from your own folders")
    func budget() throws {
        let disk = try makeDisk(), own = try makeDisk()
        defer { try? fm.removeItem(at: disk); try? fm.removeItem(at: own) }
        for i in 0..<30 { try put(disk, "\(i).txt", bytes: 10) }
        for i in 0..<8 { try put(own, "\(i).mov") }
        let r = LargeFileScan.scan(roots: LargeFileRoots(deep: [own], disks: [disk]), minBytes: 100_000, maxEntries: 10)
        #expect(r.items.count == 8)
        #expect(r.cappedFolders == [disk.lastPathComponent])
    }

    @Test("Old builds are looked for in the folders of a disk, not in its system")
    func folders() throws {
        let disk = try makeDisk(); defer { try? fm.removeItem(at: disk) }
        for name in ["work", "Applications", "Windows", ".Trashes", "$RECYCLE.BIN"] {
            try fm.createDirectory(at: disk.appending(path: name), withIntermediateDirectories: true)
        }
        #expect(OtherDisks.folders(on: disk) == [disk.appending(path: "work").path])
    }

    @Test("A Time Machine disk is never offered")
    func backups() {
        #expect(OtherDisks.isBackup(["Backups.backupdb"]))
        #expect(OtherDisks.isBackup(["2026-12-30-101500.previous", "backup_manifest.plist"]))
        #expect(!OtherDisks.isBackup(["Photos", "backup.zip", "Backups"]))
    }

    @Test("Two volumes that share their space count once")
    func together() {
        let main = DiskRoom(free: 700, total: 1000, clearable: 100)
        let sibling = DiskRoom(free: 600, total: 1000), data = DiskRoom(free: 50, total: 500), alsoData = DiskRoom(free: 50, total: 500)
        let sum = OtherDisks.together(main, main: 600, with: [sibling, data, alsoData])
        #expect(sum == DiskRoom(free: 750, total: 1500, clearable: 100))
    }

    @Test("The startup disk is not among the others, and neither is anything hidden")
    func mounted() {
        let all = OtherDisks.mounted()
        #expect(all.allSatisfy { $0.url.path != "/" && !$0.url.path.hasPrefix("/System") && $0.room.total > 0 })
    }

    @MainActor @Test("A choice is remembered")
    func remembered() throws {
        let store = try #require(UserDefaults(suiteName: "boost-disks-\(UUID().uuidString)"))
        let disk = OtherDisk(id: "A", name: "Data", url: URL(fileURLWithPath: "/nowhere"), room: DiskRoom(free: 5, total: 20))
        let choice = DiskChoice(store: store)
        choice.sample([disk])
        #expect(choice.active.isEmpty)
        #expect(choice.room(with: DiskRoom(free: 1, total: 2)).total == 2)
        choice.choose(disk, true)
        #expect(choice.room(with: DiskRoom(free: 1, total: 2)) == DiskRoom(free: 6, total: 22))
        #expect(DiskChoice(store: store).chosen == ["A"])
        choice.choose(disk, false)
        #expect(DiskChoice(store: store).chosen.isEmpty)
    }
}
