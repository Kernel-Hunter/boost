import Foundation
import Testing
@testable import BoostKit

@Suite("What is safe to clean, and what holds it")
struct SafeCleanTests {
    private let fm = FileManager.default

    private func home(_ body: (URL) throws -> Void) throws {
        let h = ProjectScan.canonical(fm.temporaryDirectory).appending(path: "safe-\(UUID().uuidString)")
        try fm.createDirectory(at: h, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: h) }
        try body(h)
    }

    private func write(_ url: URL, _ size: Int = 20_000_000) throws {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: size).write(to: url)
    }

    @Test("macOS's own caches are safe, and are not counted again under apps")
    func system() throws {
        try home { h in
            try write(h.appending(path: "Library/Caches/com.apple.helpd/a"))
            try write(h.appending(path: "Library/Caches/com.some.app/a"))
            let rows = DiskScan.scan(home: h)
            let mac = try #require(rows.first { $0.id == "system-caches" }), apps = try #require(rows.first { $0.id == "app-caches" })
            #expect(mac.caution == nil && mac.bytes >= 20_000_000)
            #expect(apps.bytes < 21_000_000)
        }
    }

    @Test("An open app that keeps a lot can be asked to quit, one that keeps a little is not named")
    func blockers() {
        var row = CleanupTarget(id: "browsers", name: "Browser caches", detail: "", paths: [], regenerates: true)
        row.bytes = 5
        row.held = [.init(bytes: 800_000_000, by: "Comet"), .init(bytes: 9_000_000, by: "Slack"), .init(bytes: 300_000_000, by: "node")]
        let found = DiskEngine.blockers(in: [row], open: ["Comet", "Slack"])
        #expect(found.map(\.name) == ["Comet"] && found.first?.bytes == 800_000_000)
        #expect(DiskEngine.list([row]).contains("in use by Comet and others"))
    }

    @discardableResult
    private func git(_ folder: URL, _ arguments: String...) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", folder.path, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"] + arguments
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        return p.terminationStatus
    }

    @Test("A worktree is offered only when nothing in it is the only copy")
    func worktrees() throws {
        try home { h in
            let project = h.appending(path: "Projects/app"), tree = project.appending(path: ".claude/worktrees/agent-1")
            try write(project.appending(path: "a.txt"), 100)
            try git(project, "init", "-q"); try git(project, "add", "."); try git(project, "commit", "-qm", "one")
            #expect(try git(project, "worktree", "add", "-q", "-b", "agent-1", tree.path) == 0)
            let later = Date().addingTimeInterval(3 * 86_400)
            #expect(Worktrees.folders(home: h).map(\.lastPathComponent) == ["worktrees"])
            #expect(Worktrees.isFinished(tree.path, now: later))
            #expect(!Worktrees.isFinished(tree.path))
            #expect(DiskScan.isSafeToDelete(tree, home: h))
            #expect(!DiskScan.isSafeToDelete(tree.appending(path: "a.txt"), home: h))
            // A new file, and a commit no branch has.
            try write(tree.appending(path: "new.txt"), 10)
            #expect(!Worktrees.isFinished(tree.path, now: later))
            try git(tree, "add", "."); try git(tree, "checkout", "-q", "--detach"); try git(tree, "commit", "-qm", "two")
            #expect(!Worktrees.isFinished(tree.path, now: later))
            try git(tree, "branch", "kept")
            #expect(Worktrees.isFinished(tree.path, now: later))
            try git(project, "worktree", "lock", tree.path)
            #expect(!Worktrees.isFinished(tree.path, now: later))
            // A clone put there by hand is no worktree.
            let clone = project.appending(path: ".claude/worktrees/clone")
            try git(project, "clone", "-q", project.path, clone.path)
            #expect(!Worktrees.isFinished(clone.path, now: later) && !DiskScan.isSafeToDelete(clone, home: h))
        }
    }

    @Test("What git ignores keeps a worktree, unless a build makes it again")
    func ignored() throws {
        #expect(Worktrees.onlyBuilds(""))
        #expect(Worktrees.onlyBuilds("!! .build/\0!! web/node_modules/\0!! .DS_Store\0"))
        #expect(!Worktrees.onlyBuilds("!! .build/\0!! .env\0"))
        #expect(!Worktrees.onlyBuilds("!! data/\0"))
        #expect(!Worktrees.onlyBuilds("?? new.txt\0"))
        try home { h in
            let project = h.appending(path: "Projects/app"), tree = project.appending(path: ".claude/worktrees/agent-1")
            try write(project.appending(path: "a.txt"), 100)
            try Data(".env\n.build\n".utf8).write(to: project.appending(path: ".gitignore"))
            try git(project, "init", "-q"); try git(project, "add", "a.txt", ".gitignore"); try git(project, "commit", "-qm", "one")
            try git(project, "worktree", "add", "-q", "-b", "agent-1", tree.path)
            let later = Date().addingTimeInterval(3 * 86_400)
            try write(tree.appending(path: ".build/x"), 100)
            #expect(Worktrees.isFinished(tree.path, now: later))
            try write(tree.appending(path: ".env"), 10)
            #expect(!Worktrees.isFinished(tree.path, now: later))
        }
    }

    @Test("A worktree goes to the Trash, also when the caches are deleted")
    func worktreeTrash() throws {
        try home { h in
            let project = h.appending(path: "Projects/app"), tree = project.appending(path: ".claude/worktrees/agent-1")
            try write(project.appending(path: "a.txt"), 100)
            try git(project, "init", "-q"); try git(project, "add", "."); try git(project, "commit", "-qm", "one")
            try git(project, "worktree", "add", "-q", "-b", "agent-1", tree.path)
            let log = project.appending(path: ".git/worktrees/agent-1/logs/HEAD").path
            try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-3 * 86_400)], ofItemAtPath: log)
            let row = try #require(DiskScan.targets(home: h).first { $0.id == "worktrees" })
            var moved: [String] = []
            let result = DiskScan.clean([row], home: h, toTrash: false, trash: { moved.append($0.lastPathComponent) })
            #expect(moved == ["agent-1"] && result.trashed > 0 && result.freed == 0)
            #expect(fm.fileExists(atPath: tree.path))
        }
    }

    @Test("A browser's cache measured while it was open goes once it has quit, and its size is reported")
    func afterQuit() throws {
        try home { h in
            let cache = h.appending(path: "Library/Caches/Vivaldi/Default/Cache/data")
            try write(cache)
            let row = try #require(DiskScan.scan(home: h, running: ["Vivaldi"]).first { $0.id == "browsers" })
            #expect(row.bytes == 0 && row.heldBytes >= 20_000_000)
            let still = DiskScan.clean([row], home: h, running: ["Vivaldi"])
            #expect(still.freed == 0 && fm.fileExists(atPath: cache.path))
            let gone = DiskScan.clean([row], home: h)
            #expect(gone.freed >= 20_000_000 && !fm.fileExists(atPath: cache.path))
        }
    }

    @Test("Never pausing by itself and adding an app turns the feature on") @MainActor
    func autoPause() {
        let pause = AutoPause.shared, was = pause.enabled
        let item = Item(baseID: "test.pause", id: "test.pause", name: "Test", category: .app, isAppleSoftware: false,
                        pids: [], rssBytes: 0, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: nil)
        defer { pause.remove("test.pause"); pause.enabled = was }
        pause.enabled = false
        pause.toggle(item)
        #expect(pause.enabled && pause.isListed(item))
    }

    @Test("A shortcut acts on everything ticked, also what a search leaves out") @MainActor
    func ticked() {
        let engine = Engine()
        engine.items = ["alpha", "beta"].map {
            Item(baseID: "test.\($0)", id: "test.\($0)", name: $0, category: .app, isAppleSoftware: false,
                 pids: [], rssBytes: 0, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: nil)
        }
        engine.selection = ["test.alpha", "test.beta"]
        engine.search = "alpha"
        #expect(engine.selectedItems(hidden: false).map(\.name) == ["alpha"])
        #expect(Set(engine.selectedItems(hidden: true).map(\.name)) == ["alpha", "beta"])
    }

    @Test("Cypress is a test browser, and packages a project runs from are not called safe")
    func ownRows() throws {
        try home { h in
            try write(h.appending(path: "Library/Caches/Cypress/16.4.0/a"))
            try write(h.appending(path: ".yarn/berry/cache/a.zip"))
            let rows = DiskScan.scan(home: h)
            #expect(rows.first { $0.id == "app-caches" } == nil)
            #expect(try #require(rows.first { $0.id == "test-browsers" }).bytes >= 20_000_000)
            #expect(try #require(rows.first { $0.id == "yarn-berry" }).caution != nil)
            #expect(rows.first { $0.id == "js" } == nil)
        }
    }

    @Test("Used and free add up to the total as written")
    func used() {
        #expect(fmtDisk(diskUsed(free: 163_600_000_000, total: 494_380_000_000)) == "330 GB")
        #expect(diskUsed(free: 0, total: 0) == 0 && diskUsed(free: 9, total: 5) == 0)
    }

    @Test("A window on another desktop or in full screen counts, one that is only kept in memory does not")
    func windows() {
        #expect(WindowPlaces.isOpen(spaces: [7], onScreen: false, current: [1]))
        #expect(WindowPlaces.isOpen(spaces: [1], onScreen: true, current: [1]))
        #expect(!WindowPlaces.isOpen(spaces: [], onScreen: false, current: [1]))
        #expect(!WindowPlaces.isOpen(spaces: [1], onScreen: false, current: [1]))
    }
}
