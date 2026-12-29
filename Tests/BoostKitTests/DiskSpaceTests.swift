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

    @Test("What was kept is named, largest first")
    func keptText() {
        typealias Held = CleanupTarget.Held
        #expect(DiskEngine.kept([]) == nil)
        #expect(DiskEngine.kept([Held(bytes: 2_000_000, by: "Mail")]) == "Kept 2 MB that Mail is using.")
        #expect(DiskEngine.kept([Held(bytes: 1_000_000, by: "Mail"), Held(bytes: 3_000_000, by: "Comet"), Held(bytes: 1_000_000, by: "Mail")])
            == "Kept 5 MB that Comet and Mail are using.")
        #expect(DiskEngine.kept([Held(bytes: 3_000_000, by: "A"), Held(bytes: 2_000_000, by: "B"), Held(bytes: 1_000_000, by: "C"), Held(bytes: 1_000_000, by: "D")])
            == "Kept 7 MB that A, B and 2 more are using.")
    }

    /// Two packages in uv's cache, one of them open.
    private func packages(_ home: URL) throws -> (row: CleanupTarget, open: OpenFiles, used: URL, handle: FileHandle) {
        let used = try put(home, ".cache/uv/archive-v0/used/lib.so")
        _ = try put(home, ".cache/uv/archive-v0/idle/lib.so")
        _ = try put(home, ".cache/uv/archive-v0/idle2/lib.so")
        let handle = try FileHandle(forReadingFrom: used)
        let open = OpenFiles.now().settled
        let row = try #require(DiskScan.scan(home: home, openFiles: open).first { $0.id == "python" })
        return (row, open, used, handle)
    }

    @Test("One package in use does not keep all the others")
    func partlyUsed() throws {
        try withHome { home in
            let (row, open, used, handle) = try packages(home)
            defer { try? handle.close() }
            // The row promises exactly what cleaning does, and says what stays.
            #expect(row.bytes == 2 * 65536)
            #expect(row.held.map(\.bytes) == [65536])
            #expect(row.held.first?.by == ProcessInfo.processInfo.processName)
            let result = DiskScan.clean([row], home: home, openFiles: open)
            #expect(result.freed == row.bytes)
            #expect(result.held == row.held)
            let left = try FileManager.default.contentsOfDirectory(atPath: home.appending(path: ".cache/uv/archive-v0").path)
            #expect(left == ["used"])
            #expect(FileManager.default.fileExists(atPath: used.path))
        }
    }

    @Test("Many packages reach the Trash as one folder")
    func partlyUsedToTrash() throws {
        try withHome { home in
            let (row, open, used, handle) = try packages(home)
            defer { try? handle.close() }
            var moved: [String] = []
            let result = DiskScan.clean([row], home: home, openFiles: open, toTrash: true) { url in
                moved = try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
                try FileManager.default.removeItem(at: url)
            }
            #expect(moved == ["idle", "idle2"])
            #expect(result.trashed == 2 * 65536)
            #expect(FileManager.default.fileExists(atPath: used.path))
            #expect(try FileManager.default.contentsOfDirectory(atPath: home.appending(path: ".cache/uv").path) == ["archive-v0"])
        }
    }

    @Test("When the Trash refuses, everything is put back")
    func trashRefuses() throws {
        try withHome { home in
            let (row, open, _, handle) = try packages(home)
            defer { try? handle.close() }
            let result = DiskScan.clean([row], home: home, openFiles: open, toTrash: true) { _ in throw CocoaError(.fileWriteNoPermission) }
            #expect(result.trashed == 0)
            #expect(result.failed == ["archive-v0"])
            let left = try FileManager.default.contentsOfDirectory(atPath: home.appending(path: ".cache/uv/archive-v0").path)
            #expect(left.sorted() == ["idle", "idle2", "used"])
        }
    }

    @Test("When someone works in the store itself, all of it stays")
    func storeItselfInUse() throws {
        try withHome { home in
            _ = try put(home, ".cache/uv/archive-v0/idle/lib.so")
            let sleeper = Process()
            sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
            sleeper.arguments = ["20"]
            sleeper.currentDirectoryURL = home.appending(path: ".cache/uv/archive-v0")
            try sleeper.run()
            defer { sleeper.terminate() }
            let row = try #require(DiskScan.targets(home: home).first { $0.id == "python" })
            let result = DiskScan.clean([row], home: home, openFiles: .now())
            #expect(result.freed == 0)
            #expect(FileManager.default.fileExists(atPath: home.appending(path: ".cache/uv/archive-v0/idle/lib.so").path))
        }
    }

    @Test("While uv has just started, its packages stay: it may be about to use any of them")
    func uvAtWork() throws {
        try withHome { home in
            _ = try put(home, ".cache/uv/archive-v0/idle/lib.so")
            let row = try #require(DiskScan.targets(home: home).first { $0.id == "python" })
            let result = DiskScan.clean([row], home: home, openFiles: .justStarted(["uv"]))
            #expect(result.freed == 0)
            #expect(result.held.map(\.by) == ["uv"])
        }
    }

    @Test("While a build runs, its cache stays, though no file in it is open", arguments: [
        ("go", "go", "Library/Caches/go-build/00/a"), ("rust", "cargo", ".cargo/registry/src/index/crate/lib.rs"),
    ])
    func buildAtWork(id: String, tool: String, file: String) throws {
        try withHome { home in
            let url = try put(home, file)
            let row = try #require(DiskScan.targets(home: home).first { $0.id == id })
            let result = DiskScan.clean([row], home: home, openFiles: .running([tool]))
            #expect(result.removed == 0)
            #expect(result.held.map(\.by) == [tool])
            #expect(FileManager.default.fileExists(atPath: url.path))
            #expect(DiskScan.clean([row], home: home, openFiles: .running(["Mail"])).removed > 0)
        }
    }

    @Test("Programs are seen by name")
    func programs() { #expect(!OpenFiles.now().programs.isEmpty) }

    @Test("What fuzzing found is not a cache: Go cannot rebuild it")
    func fuzz() throws {
        try withHome { home in
            let found = try put(home, "Library/Caches/go-build/fuzz/example.com/x/FuzzParse/abc")
            _ = try put(home, "Library/Caches/go-build/00/a")
            let row = try #require(DiskScan.targets(home: home).first { $0.id == "go" })
            #expect(DiskScan.clean([row], home: home).removed == 1)
            #expect(FileManager.default.fileExists(atPath: found.path))
        }
    }

    @Test("Poetry keeps whole environments among the caches, and those stay")
    func poetry() throws {
        try withHome { home in
            let env = try put(home, "Library/Caches/pypoetry/virtualenvs/app/bin/python")
            let row = try #require(DiskScan.targets(home: home).first { $0.id == "app-caches" })
            _ = DiskScan.clean([row], home: home)
            #expect(FileManager.default.fileExists(atPath: env.path))
        }
    }

    @Test("Emptying the Trash is always said, also next to Archives")
    func warns() {
        let all = DiskScan.targets(), trash = all.filter { $0.id == "trash" }
        let archives = all.filter(\.userData), caches = all.filter { $0.id == "go" }
        #expect(!archives.isEmpty)
        #expect(DiskView.question(for: trash + archives).contains("empties your Trash"))
        #expect(DiskView.question(for: trash + archives).contains("Xcode Archives"))
        #expect(DiskView.question(for: trash).contains("empties your Trash"))
        #expect(!DiskView.question(for: archives + caches).contains("empties your Trash"))
        #expect(!DiskView.question(for: caches).contains("Trash"))
    }

    @Test("A program started by its bare name counts through the path it was found at")
    func bareName() throws {
        try withHome { home in
            let tool = home.appending(path: "env/bin/mysleep")
            try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: tool, withDestinationURL: URL(fileURLWithPath: "/bin/sleep"))
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", "exec mysleep 20"]
            shell.environment = ["PATH": tool.deletingLastPathComponent().path]
            shell.currentDirectoryURL = URL(fileURLWithPath: "/")
            try shell.run()
            defer { shell.terminate() }
            Thread.sleep(forTimeInterval: 0.5)
            #expect(OpenFiles.now().isUsed(home.appending(path: "env").path))
        }
    }

    @Test("One package that can not be moved does not stop the rest")
    func stuckPackage() throws {
        try withHome { home in
            let (row, open, _, handle) = try packages(home)
            defer { try? handle.close() }
            let stuck = home.appending(path: ".cache/uv/archive-v0/idle")
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: stuck.path)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: stuck.path) }
            let result = DiskScan.clean([row], home: home, openFiles: open, toTrash: true) { try FileManager.default.removeItem(at: $0) }
            #expect(result.trashed == 65536)
            #expect(result.failed == ["idle"])
        }
    }

    @Test("A build folder with something open in it stays whole")
    func neverSplitsBuilds() throws {
        try withHome { home in
            let used = try put(home, "Library/Developer/Xcode/DerivedData/App/a/used")
            _ = try put(home, "Library/Developer/Xcode/DerivedData/App/b/idle")
            let handle = try FileHandle(forReadingFrom: used)
            defer { try? handle.close() }
            #expect(DiskScan.scan(home: home, openFiles: .now()).first { $0.id == "xcode-derived" }?.bytes ?? 0 == 0)
        }
    }

    @Test("A folder a program was started from counts as in use, though nothing in it is open")
    func startedFrom() throws {
        try withHome { home in
            _ = try put(home, "tool/script")
            let sleeper = Process()
            sleeper.executableURL = URL(fileURLWithPath: "/bin/sh")
            sleeper.arguments = ["-c", "sleep 20; true", home.appending(path: "tool/script").path]
            try sleeper.run()
            defer { sleeper.terminate() }
            #expect(OpenFiles.now().isUsed(home.appending(path: "tool").path))
        }
    }

    @Test("Paths are read from a program's arguments")
    func startPaths() {
        #expect(OpenFiles.paths(in: ["tool", "/c/d", "--dir=/a/b", "-v", "HOME=/x", "--n=3"]) == ["/c/d", "/a/b"])
    }

    @Test("A setting that names a cache does not make it used")
    func settingsAreNotUse() throws {
        try withHome { home in
            _ = try put(home, "cache/a")
            let sleeper = Process()
            sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
            sleeper.arguments = ["20"]
            sleeper.environment = ["SOME_CACHE": home.appending(path: "cache").path]
            sleeper.currentDirectoryURL = URL(fileURLWithPath: "/")
            try sleeper.run()
            defer { sleeper.terminate() }
            #expect(!OpenFiles.now().isUsed(home.appending(path: "cache").path))
        }
    }

    @Test("Helpers go by the name of their app", arguments: [
        ("Comet Helper (Renderer)", "Comet"), ("Claude Helper", "Claude"), ("python3.12", "python3.12"), (" Helper", " Helper"),
    ])
    func helperNames(raw: String, plain: String) { #expect(OpenFiles.plainName(raw) == plain) }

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

@Suite("What the overview measures by itself")
struct OverviewScanTests {
    @Test("Everything but large files, which macOS may ask about")
    func first() {
        #expect(DiskOverviewView.measured(filesAllowed: false) == [.caches, .projects, .aiModels, .apps])
    }

    @Test("Large files too, once they were asked for")
    func later() {
        #expect(DiskOverviewView.measured(filesAllowed: true) == [.caches, .projects, .largeFiles, .aiModels, .apps])
    }

    @Test("A kind that was never measured is offered, not left out")
    func offered() {
        #expect(DiskOverviewView.offersFiles(measured: false, scanning: false))
        #expect(!DiskOverviewView.offersFiles(measured: false, scanning: true))
        #expect(!DiskOverviewView.offersFiles(measured: true, scanning: false))
    }
}
