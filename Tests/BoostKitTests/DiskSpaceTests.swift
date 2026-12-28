import Testing
import Foundation
@testable import BoostKit

@Suite("Space map layout")
struct SpaceMapTests {
    private let area = CGRect(x: 0, y: 0, width: 600, height: 300)

    @Test("Every tile's area is its share of the whole, and none overlap")
    func proportional() {
        let values: [Double] = [60, 25, 10, 4, 1]
        let tiles = SpaceMap.layout(values, in: area)
        #expect(tiles.count == 5)
        for (value, tile) in zip(values, tiles) {
            #expect(abs(tile.width * tile.height - area.width * area.height * value / 100) < 1)
            #expect(area.insetBy(dx: -0.01, dy: -0.01).contains(tile))
        }
        for i in tiles.indices { for j in tiles.indices where j > i {
            let both = tiles[i].intersection(tiles[j])
            #expect(both.isNull || both.width * both.height < 0.01)
        } }
    }

    @Test("Tiles stay close to square rather than turning into slivers")
    func shape() {
        for t in SpaceMap.layout([5, 5, 4, 4, 3, 3], in: area) {
            #expect(max(t.width / t.height, t.height / t.width) < 3)
        }
    }

    @Test("Nothing to show gives nothing, and zero takes no room")
    func edges() {
        #expect(SpaceMap.layout([], in: area).isEmpty)
        #expect(SpaceMap.layout([0, 0], in: area).allSatisfy { $0.width * $0.height == 0 })
        #expect(SpaceMap.layout([1], in: area) == [area])
    }

    @Test("Small things are gathered into one tile that says how many")
    func gathers() {
        let items = (1...10).map { SpaceItem(id: "\($0)", name: "\($0)", bytes: UInt64($0) * 100) }
        let shown = SpaceMap.gather(items, keep: 3)
        #expect(shown.map(\.name) == ["10", "9", "8", "7 more"])
        #expect(shown.last?.bytes == 2800)
        #expect(SpaceMap.gather(Array(items.prefix(3)), keep: 3).count == 3)
    }
}

@Suite("Cleaning")
struct CleaningTests {
    private func withHome(_ body: (URL) throws -> Void) throws {
        let home = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: "boost-clean-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try body(home)
    }

    private func put(_ home: URL, _ path: String) throws -> URL {
        let url = home.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((0..<65536).map { _ in UInt8.random(in: 0...255) }).write(to: url)
        return url
    }

    @Test("Only what a tool rebuilds by itself is called safe")
    func labels() {
        let safe = Set(DiskScan.targets().filter { $0.caution == nil }.map(\.id))
        #expect(safe.isSuperset(of: ["homebrew", "js", "python", "xcode-derived", "go"]))
        #expect(safe.isDisjoint(with: ["trash", "xcode-archives", "app-caches", "logs", "test-browsers", "device-support"]))
    }

    @Test("A cache with a file open in it is left alone")
    func openFiles() throws {
        try withHome { home in
            let used = try put(home, "Library/Caches/Homebrew/downloads/used")
            _ = try put(home, "Library/Caches/Homebrew/other/idle")
            let handle = try FileHandle(forReadingFrom: used)
            defer { try? handle.close() }
            let open = OpenFiles.now()
            #expect(open.isUsed(home.appending(path: "Library/Caches/Homebrew/downloads").path))
            #expect(open.use(of: home.appending(path: "Library/Caches/Homebrew/other").path) == nil)
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "homebrew" })
            let result = DiskScan.clean([row], home: home, openFiles: open)
            #expect(result.removed == 1)
            #expect(result.inUse == ["downloads"])
            #expect(FileManager.default.fileExists(atPath: used.path))
        }
    }

    @Test("Choosing the Trash moves caches there instead of deleting them")
    func toTrash() throws {
        try withHome { home in
            let file = try put(home, "Library/Caches/Homebrew/a")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "homebrew" })
            var moved: [URL] = []
            let result = DiskScan.clean([row], home: home, toTrash: true) { url in
                moved.append(url)
                try FileManager.default.removeItem(at: url)
            }
            #expect(moved.map(\.lastPathComponent) == ["a"])
            #expect(result.trashed == 65536)
            #expect(result.freed == 0)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test("Moving to the Trash never empties the Trash")
    func trashSurvives() throws {
        try withHome { home in
            let old = try put(home, ".Trash/old")
            _ = try put(home, "Library/Caches/Homebrew/a")
            let rows = DiskScan.scan(home: home).filter { ["trash", "homebrew"].contains($0.id) }
            #expect(rows.count == 2)
            let result = DiskScan.clean(rows, home: home, toTrash: true) {
                try FileManager.default.moveItem(at: $0, to: home.appending(path: ".Trash/moved"))
            }
            #expect(FileManager.default.fileExists(atPath: old.path))
            #expect(FileManager.default.fileExists(atPath: home.appending(path: ".Trash/moved").path))
            #expect(result.freed == 0)
        }
    }

    @Test("Emptying the Trash is counted apart: those files were counted when they went in")
    func emptied() throws {
        try withHome { home in
            _ = try put(home, ".Trash/old")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "trash" })
            let result = DiskScan.clean([row], home: home)
            #expect(result.freed == 65536)
            #expect(result.emptied == 65536)
        }
    }

    @Test("A file that is only mapped, or a folder someone works in, counts as in use")
    func mapped() throws {
        try withHome { home in
            let file = try put(home, "lib/used.dylib")
            let fd = open(file.path, O_RDONLY)
            let map = try #require(mmap(nil, 65536, PROT_READ, MAP_PRIVATE, fd, 0))
            close(fd)
            defer { munmap(map, 65536) }
            let work = home.appending(path: "work")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let sleeper = Process()
            sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
            sleeper.arguments = ["20"]
            sleeper.currentDirectoryURL = work
            try sleeper.run()
            defer { sleeper.terminate() }
            let start = Date()
            let open = OpenFiles.now()
            #expect(open.isUsed(home.appending(path: "lib").path))
            #expect(open.isUsed(work.path))
            #expect(Date().timeIntervalSince(start) < 5)
        }
    }

    @Test("When open files cannot be read, everything counts as in use")
    func unknown() { #expect(OpenFiles.unknown.isUsed("/any/thing")) }

    @Test("A scheduled clean is due after its interval, and never when off")
    func due() {
        let now = Date()
        #expect(!CleanSchedule.off.isDue(last: nil, now: now))
        #expect(CleanSchedule.weekly.isDue(last: nil, now: now))
        #expect(!CleanSchedule.weekly.isDue(last: now.addingTimeInterval(-6 * 86_400), now: now))
        #expect(CleanSchedule.weekly.isDue(last: now.addingTimeInterval(-7 * 86_400), now: now))
        #expect(!CleanSchedule.monthly.isDue(last: now.addingTimeInterval(-29 * 86_400), now: now))
        // A clock set back must not hold cleaning off for ever.
        #expect(CleanSchedule.weekly.isDue(last: now.addingTimeInterval(86_400), now: now))
    }

    @Test("History survives a save, newest first, and adds up what was freed")
    func history() throws {
        try withHome { home in
            let file = home.appending(path: "x/cleaned.json")
            var log = CleanLog()
            log.add(.init(date: Date(timeIntervalSince1970: 1), what: "Homebrew", bytes: 100, trashed: false))
            log.add(.init(date: Date(timeIntervalSince1970: 2), what: "Projects", bytes: 50, trashed: true))
            log.add(.init(date: Date(timeIntervalSince1970: 3), what: "Nothing", bytes: 0, trashed: true))
            log.save(to: file)
            let back = CleanLog.load(from: file)
            #expect(back.entries.map(\.what) == ["Projects", "Homebrew"])
            #expect(back.total == 150)
        }
    }

    @Test("A broken history file starts a new one rather than failing")
    func brokenHistory() throws {
        try withHome { home in
            let file = home.appending(path: "cleaned.json")
            try Data("nope".utf8).write(to: file)
            #expect(CleanLog.load(from: file).entries.isEmpty)
        }
    }
}

@Suite("Disk sizes")
struct DiskSizeFormatTests {
    @Test("Counted as Finder counts them", arguments: [
        (UInt64(999), "999 B"), (64_000, "64 KB"), (53_400_000, "53 MB"),
        (14_550_000_000, "14.55 GB"), (1_500_000_000_000, "1.50 TB"),
    ])
    func sizes(bytes: UInt64, text: String) { #expect(fmtSize(bytes) == text) }

    @Test("Free space has no decimals until it is a terabyte")
    func disk() {
        #expect(fmtDisk(598_400_000_000) == "598 GB")
        #expect(fmtDisk(1_995_000_000_000) == "2.0 TB")
        #expect(fmtDisk(53_000_000) == "53 MB")
    }
}

@Suite("Folder measuring")
struct FolderMeasureTests {
    @Test("Gives the newest change inside, and stops when told to")
    func datesAndCancel() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "boost-m-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir.appending(path: "a/b"), withIntermediateDirectories: true)
        try Data(count: 10).write(to: dir.appending(path: "a/b/f"))
        let later = Date().addingTimeInterval(5000)
        try FileManager.default.setAttributes([.modificationDate: later], ofItemAtPath: dir.appending(path: "a/b/f").path)
        let m = FolderSize.measure(dir)
        #expect(abs(try #require(m.newestModified).timeIntervalSince(later)) < 1)
        #expect(m.newestAccessed != nil)
        #expect(!m.cancelled)
        #expect(FolderSize.measure(dir, isCancelled: { true }).cancelled)
    }
}
