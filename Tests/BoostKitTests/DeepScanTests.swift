import Foundation
import Testing
@testable import BoostKit

/// Rows that reach further than the first ones: each has a way to go wrong
/// that the test names.
@Suite("Deeper cache scan")
struct DeepScanTests {
    private let fm = FileManager.default

    private func home(_ files: [String]) throws -> URL {
        let home = fm.temporaryDirectory.appending(path: "deep-\(UUID().uuidString)")
        for file in files {
            let url = home.appending(path: file)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 7, count: 20_000).write(to: url)
        }
        return home
    }

    private func row(_ id: String, _ home: URL, running: Set<String> = [], open: OpenFiles = .none) -> CleanupTarget? {
        DiskScan.scan(home: home, running: running, openFiles: open).first { $0.id == id }
    }

    private func exists(_ home: URL, _ path: String) -> Bool { fm.fileExists(atPath: home.appending(path: path).path) }

    @Test("npx packages go one by one: what a server runs from stays")
    func npx() throws {
        let h = try home([".npm/_npx/aaa/node_modules/x.js", ".npm/_npx/bbb/node_modules/y.js", ".npm/_npx/new/z.js"])
        defer { try? fm.removeItem(at: h) }
        let old = Date(timeIntervalSinceNow: -7200)
        for name in ["aaa", "bbb"] { try fm.setAttributes([.modificationDate: old], ofItemAtPath: h.appending(path: ".npm/_npx/\(name)").path) }
        let real = OpenFiles.none.real(h.path)
        let open = OpenFiles.holding(["\(real)/.npm/_npx/aaa/node_modules/.bin/server": "node"])
        // A server that renamed itself names no folder, so with Node running none go.
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h, openFiles: .running(["node"]))
        #expect(exists(h, ".npm/_npx/bbb"))
        let js = try #require(row("npx", h, open: open))
        #expect(js.held.map(\.by).sorted() == ["node", "npx"])
        _ = DiskScan.clean([js], home: h, openFiles: open)
        #expect(exists(h, ".npm/_npx/aaa") && !exists(h, ".npm/_npx/bbb"))
        // Just made: npx may still be filling it.
        #expect(exists(h, ".npm/_npx/new"))
    }

    @Test("Tools run with npx may hold an AI tool's memory, so nobody loses them by Choose Safe")
    func npxMemory() throws {
        let h = try home([".npm/_npx/abc/node_modules/server-memory/dist/memory.jsonl", ".npm/_cacache/x"])
        defer { try? fm.removeItem(at: h) }
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-90_000)], ofItemAtPath: h.appending(path: ".npm/_npx/abc").path)
        let all = DiskScan.scan(home: h, openFiles: .none)
        #expect(all.first { $0.id == "npx" }?.caution != nil && !DiskScan.safeIDs(all).contains("npx"))
        _ = DiskScan.clean(all.filter { $0.caution == nil }, home: h)
        #expect(exists(h, ".npm/_npx/abc/node_modules/server-memory/dist/memory.jsonl") && !exists(h, ".npm/_cacache/x"))
    }

    @Test("Playwright's browsers go, the logins of its tools stay")
    func playwright() throws {
        let c = "Library/Caches/ms-playwright"
        let h = try home(["\(c)/chromium-1200/a", "\(c)/chromium_headless_shell-1200/a", "\(c)/daemon/x/ud-work/Cookies", "\(c)-mcp/profile/Cookies"])
        defer { try? fm.removeItem(at: h) }
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h)
        #expect(!exists(h, "\(c)/chromium-1200") && !exists(h, "\(c)/chromium_headless_shell-1200"))
        #expect(exists(h, "\(c)/daemon/x/ud-work/Cookies") && exists(h, "\(c)-mcp/profile/Cookies"))
    }

    @Test("Cargo's git copies go, its settings, tools and login never")
    func cargo() throws {
        let h = try home([".cargo/git/db/a/pack", ".cargo/git/checkouts/a/f", ".cargo/bin/tool", ".cargo/credentials.toml", ".cargo/config.toml"])
        defer { try? fm.removeItem(at: h) }
        let rust = try #require(row("rust", h))
        #expect(row("rust", h, open: .running(["cargo"]))?.bytes ?? 0 == 0)
        _ = DiskScan.clean([rust], home: h)
        #expect(!exists(h, ".cargo/git/db") && exists(h, ".cargo/bin/tool") && exists(h, ".cargo/credentials.toml") && exists(h, ".cargo/config.toml"))
    }

    @Test("Go modules are read-only, and still go, only when it is really Go's folder")
    func goModules() throws {
        let h = try home(["go/pkg/mod/cache/download/x.zip", "go/pkg/mod/example.com/m@v1/a.go", "go/bin/tool"])
        defer { try? fm.removeItem(at: h) }
        let locked = h.appending(path: "go/pkg/mod/example.com/m@v1").path
        chmod(locked + "/a.go", 0o444); chmod(locked, 0o555)
        let go = try #require(row("go-modules", h))
        #expect(go.caution != nil)
        #expect(row("go-modules", h, open: .running(["gopls"]))?.bytes ?? 0 == 0)
        let result = DiskScan.clean([go], home: h)
        #expect(result.failed.isEmpty && !exists(h, "go/pkg/mod/example.com") && exists(h, "go/bin/tool"))
        let mine = try home(["go/pkg/mod/my-notes/a.txt"])
        defer { try? fm.removeItem(at: mine) }
        #expect(row("go-modules", mine) == nil)
    }

    @Test("When the Trash refuses, a read-only folder is locked again")
    func relocks() throws {
        let h = try home(["go/pkg/mod/cache/download/x.zip", "go/pkg/mod/example.com/m@v1/a.go"])
        let locked = h.appending(path: "go/pkg/mod/example.com/m@v1").path
        defer { chmod(locked, 0o755); try? fm.removeItem(at: h) }
        chmod(locked, 0o555)
        let go = try #require(row("go-modules", h))
        let result = DiskScan.clean([go], home: h, toTrash: true, trash: { _ in throw CocoaError(.fileWriteNoPermission) })
        #expect(result.failed.contains("example.com"))
        #expect(try fm.attributesOfItem(atPath: locked)[.posixPermissions] as? Int == 0o555)
    }

    @Test("Read-only folders in the Trash can be emptied")
    func emptiesLocked() throws {
        let h = try home([".Trash/m@v1/a.go"])
        defer { try? fm.removeItem(at: h) }
        chmod(h.appending(path: ".Trash/m@v1").path, 0o555)
        let result = DiskScan.clean([try #require(row("trash", h))], home: h)
        #expect(result.failed.isEmpty && !exists(h, ".Trash/m@v1"))
    }

    @Test("Changes a commit hook saved for you stay")
    func patches() throws {
        let h = try home([".cache/pre-commit/repo1/f", ".cache/pre-commit/patch1700000000-12", ".cache/prek/repos/a/f", ".cache/prek/patches/p.patch"])
        defer { try? fm.removeItem(at: h) }
        _ = DiskScan.clean([try #require(row("hooks", h))], home: h)
        #expect(!exists(h, ".cache/pre-commit/repo1") && !exists(h, ".cache/prek/repos/a"))
        #expect(exists(h, ".cache/pre-commit/patch1700000000-12") && exists(h, ".cache/prek/patches/p.patch"))
    }

    private let app = "Library/Application Support/Acme"

    @Test("Caches inside apps are known by their shape, and nothing beside them is touched")
    func shapes() throws {
        let h = try home(["\(app)/Local State", "\(app)/GPUCache/d", "\(app)/Cache/Cache_Data/f", "\(app)/Local Storage/chats",
                          "\(app)/Default/Network Persistent State", "\(app)/Default/Code Cache/js/f", "\(app)/Default/Login Data",
                          "\(app)/Default/Service Worker/CacheStorage/f",
                          "Library/Application Support/Notes App/Cache/my-only-copy.txt",
                          "Library/Application Support/Other/Local State", "Library/Application Support/Other/Cache/my-only-copy.txt"])
        defer { try? fm.removeItem(at: h) }
        let apps = try #require(row("inside-apps", h))
        #expect(apps.caution == nil)
        _ = DiskScan.clean([apps], home: h)
        for gone in ["GPUCache/d", "Cache/Cache_Data", "Default/Code Cache/js"] { #expect(!exists(h, "\(app)/\(gone)"), "\(gone)") }
        for kept in ["Local State", "Local Storage/chats", "Default/Login Data", "Default/Service Worker/CacheStorage/f"] { #expect(exists(h, "\(app)/\(kept)"), "\(kept)") }
        #expect(exists(h, "Library/Application Support/Notes App/Cache/my-only-copy.txt"))
        #expect(exists(h, "Library/Application Support/Other/Cache/my-only-copy.txt"))
    }

    @Test("The caches of an open app stay, and it is named")
    func openApp() throws {
        let h = try home(["\(app)/Local State", "\(app)/GPUCache/d"])
        defer { try? fm.removeItem(at: h) }
        let apps = try #require(DiskScan.scan(home: h, running: ["Acme", "com.acme.app"], openFiles: .none).first { $0.id == "inside-apps" } ?? CleanupTarget(id: "none", name: "", detail: "", paths: [], regenerates: true))
        #expect(apps.bytes == 0)
        _ = DiskScan.clean(DiskScan.targets(home: h).filter { $0.id == "inside-apps" }, home: h, running: ["Acme"])
        #expect(exists(h, "\(app)/GPUCache/d"))
    }

    @Test("An app whose folder has another name is still seen as open")
    func otherName() throws {
        let h = try home(["\(app)/Local State", "\(app)/GPUCache/d", "\(app)/Local Storage/lock"])
        defer { try? fm.removeItem(at: h) }
        let open = OpenFiles.holding(["\(OpenFiles.none.real(h.path))/\(app)/Local Storage/lock": "Totally Different"])
        _ = DiskScan.clean(DiskScan.targets(home: h).filter { $0.id == "inside-apps" }, home: h, running: ["Totally Different"], openFiles: open)
        #expect(exists(h, "\(app)/GPUCache/d"))
    }

    @Test("An app opened while others were being cleaned is noticed")
    func openedMeanwhile() throws {
        let h = try home(["\(app)/Local State", "\(app)/GPUCache/d", "Library/Application Support/Zed App/Local State", "Library/Application Support/Zed App/GPUCache/d"])
        defer { try? fm.removeItem(at: h) }
        var asked = 0
        func apps() -> Set<String> { asked += 1; return asked > 1 ? ["Zed App"] : [] }
        _ = DiskScan.clean(DiskScan.targets(home: h).filter { $0.id == "inside-apps" }, home: h, running: apps())
        #expect(!exists(h, "\(app)/GPUCache/d") && exists(h, "Library/Application Support/Zed App/GPUCache/d"))
    }

    @Test("Your own file inside an app's Cache folder stays")
    func besideCacheData() throws {
        let h = try home(["\(app)/Local State", "\(app)/Cache/Cache_Data/f", "\(app)/Cache/drafts/only-copy.txt", "Library/Application Support/Notes/Projects/Cache/mine.txt"])
        defer { try? fm.removeItem(at: h) }
        _ = DiskScan.clean(DiskScan.targets(home: h).filter { $0.id == "inside-apps" }, home: h)
        #expect(!exists(h, "\(app)/Cache/Cache_Data") && exists(h, "\(app)/Cache/drafts/only-copy.txt"))
        #expect(!DiskScan.isSafeToDelete(h.appending(path: "Library/Application Support/Notes/Projects/Cache/mine.txt"), home: h))
    }

    @Test("A folder swapped for a link during the clean is not followed")
    func swapped() throws {
        let h = try home([".npm/_cacache/a", ".npm/_cacache/b", "Documents/b"])
        defer { try? fm.removeItem(at: h) }
        let cache = h.appending(path: ".npm/_cacache")
        let js = try #require(row("js", h))
        let result = DiskScan.clean([js], home: h, toTrash: true, trash: { url in
            guard url.lastPathComponent == "a" else { return try fm.removeItem(at: url) }
            try fm.moveItem(at: cache, to: h.appending(path: "gone"))
            try fm.createSymbolicLink(at: cache, withDestinationURL: h.appending(path: "Documents"))
        })
        #expect(exists(h, "Documents/b") && !result.refused.isEmpty)
    }

    @Test("Dart packages need a thought, and wait for Dart")
    func dart() throws {
        let h = try home([".pub-cache/hosted/p/f", ".pub-cache/bin/tool"])
        defer { try? fm.removeItem(at: h) }
        #expect(row("dart", h)?.caution != nil)
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h, openFiles: .running(["dart"]))
        #expect(exists(h, ".pub-cache/hosted/p/f"))
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h)
        #expect(!exists(h, ".pub-cache/hosted/p") && exists(h, ".pub-cache/bin/tool"))
    }

    @Test("With one Go module in use the rest are still offered next time")
    func goProof() throws {
        let h = try home(["go/pkg/mod/cache/download/x.zip", "go/pkg/mod/a.com/m/a.go", "go/pkg/mod/b.com/m/b.go"])
        defer { try? fm.removeItem(at: h) }
        let open = OpenFiles.holding(["\(OpenFiles.none.real(h.path))/go/pkg/mod/a.com/m/a.go": "Editor"])
        _ = DiskScan.clean([try #require(row("go-modules", h))], home: h, openFiles: open)
        #expect(exists(h, "go/pkg/mod/a.com") && !exists(h, "go/pkg/mod/b.com"))
        #expect(row("go-modules", h) != nil)
    }

    @Test("A link in the way is not followed")
    func links() throws {
        let h = try home(["Documents/Acme/Local State", "Documents/Acme/GPUCache/mine", "Projects/mod/cache/download/x", "Projects/mod/mine/x"])
        defer { try? fm.removeItem(at: h) }
        try fm.createDirectory(at: h.appending(path: "Library/Application Support"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: h.appending(path: app), withDestinationURL: h.appending(path: "Documents/Acme"))
        try fm.createDirectory(at: h.appending(path: "go"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: h.appending(path: "go/pkg"), withDestinationURL: h.appending(path: "Projects"))
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h)
        #expect(exists(h, "Documents/Acme/GPUCache/mine") && exists(h, "Projects/mod/mine/x"))
    }

    @Test("Accounts, iCloud, password managers and models are not caches to clear", arguments: [
        "com.apple.appleaccountd", "com.apple.amsaccountsd", "com.apple.akd", "com.apple.bird", "com.apple.cloudd", "com.apple.iCloudHelper",
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop", "com.apple.dock.iconcache", "com.apple.finder", "huggingface",
    ])
    func keeps(name: String) throws {
        let h = try home(["Library/Caches/\(name)/f"])
        defer { try? fm.removeItem(at: h) }
        #expect(row("app-caches", h) == nil)
        _ = DiskScan.clean(DiskScan.targets(home: h), home: h)
        #expect(exists(h, "Library/Caches/\(name)/f"))
    }

    @Test("Spotify's cache stays when it holds music kept for offline")
    func spotify() throws {
        let music = "Library/Caches/com.spotify.client/Data/f"
        let plain = try home([music]), offline = try home([music, "Library/Application Support/Spotify/PersistentCache/offline.bnk"])
        defer { for h in [plain, offline] { try? fm.removeItem(at: h) } }
        #expect(row("app-caches", plain) != nil)
        #expect(row("app-caches", offline) == nil)
    }

    @Test("Compiled modules wait for the compiler")
    func modules() throws {
        let h = try home(["DarwinCache/clang/ModuleCache/A/x.pcm", "DarwinCache/other/f"])
        defer { try? fm.removeItem(at: h) }
        #expect(row("modules", h, open: .running(["swift-frontend"]))?.bytes ?? 0 == 0)
        _ = DiskScan.clean([try #require(row("modules", h))], home: h)
        #expect(!exists(h, "DarwinCache/clang/ModuleCache/A") && exists(h, "DarwinCache/other/f"))
    }

    @Test("Only the videos of the aerial wallpapers, never what sits beside them")
    func aerials() throws {
        let base = "Library/Application Support/com.apple.wallpaper/aerials"
        let h = try home(["\(base)/videos/UNUSED-7.mov", "\(base)/videos/CHOSEN-1.mov", "Library/Application Support/com.apple.wallpaper/Store/Index.plist", "\(base)/thumbnails/a.png", "\(base)/manifest/entries.json"])
        defer { try? fm.removeItem(at: h) }
        let store = h.appending(path: "Library/Application Support/com.apple.wallpaper/Store/Index.plist")
        try fm.removeItem(at: store)
        #expect(row("aerials", h) == nil)   // no settings to read: nothing goes
        try PropertyListSerialization.data(fromPropertyList: ["assetID": "CHOSEN-1"], format: .binary, options: 0).write(to: store)
        let videos = try #require(row("aerials", h))
        #expect(videos.caution != nil)
        _ = DiskScan.clean([videos], home: h)
        #expect(exists(h, "\(base)/videos/CHOSEN-1.mov"))
        #expect(!exists(h, "\(base)/videos/UNUSED-7.mov") && exists(h, "\(base)/thumbnails/a.png") && exists(h, "\(base)/manifest/entries.json"))
    }
}

@Suite("Scan means everything")
struct ScanEverythingTests {
    @Test("Every part is scanned, large files too")
    func all() {
        #expect(DiskSpaceScan.parts(busy: []) == [.caches, .projects, .largeFiles, .aiModels, .apps])
    }

    @Test("A part that is moving files right now is left to finish")
    func busy() {
        #expect(DiskSpaceScan.parts(busy: [.projects]) == [.caches, .largeFiles, .aiModels, .apps])
    }

    @Test("Unticking while it scans is respected")
    @MainActor func ticks() async throws {
        let engine = DiskEngine(targets: [CleanupTarget(id: "a", name: "A", detail: "", paths: [], regenerates: true)])
        engine.selection = ["a", "js"]
        engine.scan(keepingTicks: true)
        engine.selection.remove("js")
        for _ in 0..<600 where engine.scanning { try await Task.sleep(for: .milliseconds(100)) }
        #expect(!engine.scanning && !engine.selection.contains("js"))
        engine.selection = ["js"]
        engine.scan()
        #expect(engine.selection.isEmpty)
    }

    @Test("A schedule never covers a row you have not seen")
    func schedule() {
        func row(_ id: String, _ bytes: UInt64 = 5) -> CleanupTarget {
            var t = CleanupTarget(id: id, name: id, detail: "", paths: [], regenerates: true)
            t.bytes = bytes
            return t
        }
        func shows(_ rows: [CleanupTarget], _ agreed: Set<String>, due: Bool, _ s: CleanSchedule = .weekly) -> Bool {
            DiskEngine.mustShow(rows, agreed: agreed, schedule: s, due: due)
        }
        #expect(shows([row("a")], [], due: true) && !shows([row("a")], [], due: false))
        #expect(!shows([row("a")], ["a"], due: true) && shows([row("a"), row("new")], ["a"], due: false))
        #expect(!shows([row("a"), row("new", 0)], ["a"], due: true) && !shows([row("a")], [], due: true, .off))
    }

    @Test("Updates that install by themselves do not take the screen")
    func quiet() {
        #expect(Updates.showsNow(installsByItself: false, inFront: false))
        #expect(!Updates.showsNow(installsByItself: true, inFront: false) && Updates.showsNow(installsByItself: true, inFront: true))
    }
}
