import Foundation
import Testing
@testable import BoostKit

/// What Boost found and then hid, or did not call safe although it is.
@Suite("Nothing cleanable stays hidden")
struct CleanupGapTests {
    private let fm = FileManager.default
    private let old = Date(timeIntervalSinceNow: -90_000)

    private func home(_ files: [String]) throws -> URL {
        let home = fm.temporaryDirectory.appending(path: "gap-\(UUID().uuidString)")
        for file in files {
            let url = home.appending(path: file)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 7, count: 20_000).write(to: url)
        }
        return home
    }

    /// A folder the way npx leaves it, last used at `used`.
    private func tool(_ name: String, package: String, in home: URL, used: Date? = nil) throws {
        let folder = home.appending(path: ".npm/_npx/\(name)")
        let modules = folder.appending(path: "node_modules")
        try fm.createDirectory(at: modules, withIntermediateDirectories: true)
        for file in ["index.js", ".package-lock.json"] {
            let url = modules.appending(path: file)
            try Data(repeating: 7, count: 20_000).write(to: url)
            try fm.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        }
        try Data("{\"dependencies\":{\"\(package)\":\"^1.0.0\"}}".utf8).write(to: folder.appending(path: "package.json"))
        try fm.setAttributes([.modificationDate: used ?? old], ofItemAtPath: folder.path)
    }

    private func row(_ id: String, _ home: URL, running: Set<String> = [], open: OpenFiles = .none) -> CleanupTarget? {
        DiskScan.scan(home: home, running: running, openFiles: open).first { $0.id == id }
    }
    private func clean(_ id: String, _ home: URL, running: Set<String> = [], open: OpenFiles = .none) {
        _ = DiskScan.clean(DiskScan.targets(home: home).filter { $0.id == id }, home: home, running: running, openFiles: open)
    }
    private func exists(_ home: URL, _ path: String) -> Bool { fm.fileExists(atPath: home.appending(path: path).path) }

    @Test("A server that renamed itself keeps its own npx folder, not all of them")
    func renamed() throws {
        let h = try home([])
        defer { try? fm.removeItem(at: h) }
        try tool("aaa", package: "chrome-devtools-mcp", in: h)
        try tool("bbb", package: "@scope/server-pdf", in: h)
        try tool("ccc", package: "hyperframes", in: h)
        let open = OpenFiles.renamed(["chrome-devtools-mcp": old, "npm exec @scope/server-pdf@latest --stdio": old.addingTimeInterval(3600)])
        #expect(row("npx-tools", h, open: open)?.held.map(\.by) == ["node"])
        clean("npx-tools", h, open: open)
        #expect(exists(h, ".npm/_npx/aaa") && exists(h, ".npm/_npx/bbb") && !exists(h, ".npm/_npx/ccc"))
    }

    @Test("A Node program that matches no folder keeps every folder used since it started")
    func unmatched() throws {
        let h = try home([])
        defer { try? fm.removeItem(at: h) }
        let started = Date(timeIntervalSinceNow: -7200)
        try tool("before", package: "one", in: h)
        try tool("since", package: "two", in: h, used: started.addingTimeInterval(60))
        try tool("just-before", package: "three", in: h, used: started.addingTimeInterval(-300))
        clean("npx-tools", h, open: .renamed(["my server": started]))
        #expect(!exists(h, ".npm/_npx/before") && exists(h, ".npm/_npx/since") && exists(h, ".npm/_npx/just-before"))
    }

    @Test("Node running with no start time known keeps them all")
    func unknownStart() throws {
        let h = try home([])
        defer { try? fm.removeItem(at: h) }
        try tool("aaa", package: "one", in: h)
        clean("npx-tools", h, open: .renamed(["my server": .distantPast]))
        #expect(exists(h, ".npm/_npx/aaa"))
    }

    @Test("Notes a tool wrote beside its code are never in the safe row")
    func notes() throws {
        let h = try home([])
        defer { try? fm.removeItem(at: h) }
        try tool("plain", package: "one", in: h)
        try tool("memory", package: "two", in: h)
        try tool("deep", package: "three", in: h)
        try tool("half", package: "four", in: h)
        try Data(repeating: 7, count: 20_000).write(to: h.appending(path: ".npm/_npx/memory/memory.jsonl"))
        try fm.createDirectory(at: h.appending(path: ".npm/_npx/deep/node_modules/x/dist"), withIntermediateDirectories: true)
        try Data(repeating: 7, count: 20_000).write(to: h.appending(path: ".npm/_npx/deep/node_modules/x/dist/memory.jsonl"))
        try fm.removeItem(at: h.appending(path: ".npm/_npx/half/node_modules/.package-lock.json"))
        for name in ["memory", "deep", "half"] { try fm.setAttributes([.modificationDate: old], ofItemAtPath: h.appending(path: ".npm/_npx/\(name)").path) }

        let all = DiskScan.scan(home: h)
        #expect(DiskScan.safeIDs(all).contains("npx-tools") && !DiskScan.safeIDs(all).contains("npx"))
        #expect(all.first { $0.id == "npx" }?.caution != nil)
        clean("npx-tools", h)
        #expect(!exists(h, ".npm/_npx/plain") && exists(h, ".npm/_npx/memory") && exists(h, ".npm/_npx/deep") && exists(h, ".npm/_npx/half"))
    }

    @Test("Notes older than the last update of the tool are still notes")
    func updated() throws {
        let h = try home([])
        defer { try? fm.removeItem(at: h) }
        try tool("beside", package: "one", in: h)
        try tool("within", package: "two", in: h)
        for (name, notes) in [("beside", "memory.jsonl"), ("within", "node_modules/memory.jsonl")] {
            let folder = h.appending(path: ".npm/_npx/\(name)")
            let url = folder.appending(path: notes)
            try Data(repeating: 7, count: 20_000).write(to: url)
            try fm.setAttributes([.modificationDate: old.addingTimeInterval(-600)], ofItemAtPath: url.path)
        }
        // Updated long after the folder was made.
        let within = h.appending(path: ".npm/_npx/within")
        try fm.setAttributes([.creationDate: old.addingTimeInterval(-86_400)], ofItemAtPath: within.path)
        clean("npx-tools", h)
        #expect(exists(h, ".npm/_npx/beside/memory.jsonl") && exists(h, ".npm/_npx/within/node_modules/memory.jsonl"))
    }

    @Test("What changed its answer between looking and removing stays")
    func changedMind() {
        #expect(DiskScan.staysAfterAll(.leave) && DiskScan.staysAfterAll(.inUse) && !DiskScan.staysAfterAll(.remove))
    }

    @Test("An open browser's cache is counted once")
    func openBrowser() throws {
        let h = try home(["Library/Caches/Google/Chrome/Default/Cache/c", "Library/Caches/Google/Other/d"])
        defer { try? fm.removeItem(at: h) }
        let running: Set<String> = ["com.google.Chrome", "Google Chrome"]
        let one = FolderSize.bytes(of: h.appending(path: "Library/Caches/Google/Other"), links: FolderSize.LinkSet())
        let all = DiskScan.targets(home: h).filter { ["app-caches", "browsers"].contains($0.id) }
        let result = DiskScan.clean(all, home: h, running: running)
        // Other caches in Google's folder are not web caches, so they wait for Chrome.
        #expect(result.freed == one && result.held.reduce(0) { $0 + $1.bytes } == one)
    }

    @Test("Browser caches in other shapes are found too")
    func shapes() throws {
        let h = try home(["Library/Caches/Vivaldi/Cache/a", "Library/Caches/Arc/User Data/Default/Cache/b"])
        defer { try? fm.removeItem(at: h) }
        clean("browsers", h)
        #expect(!exists(h, "Library/Caches/Vivaldi/Cache") && !exists(h, "Library/Caches/Arc/User Data/Default/Cache"))
    }

    @Test("A beta set as default without its platform stays")
    func beta() throws {
        let h = try home(["1.98.0-beta.2", "1.90.0"].map { ".rustup/toolchains/\($0)-aarch64-apple-darwin/bin/rustc" })
        defer { try? fm.removeItem(at: h) }
        try Data("default_toolchain = \"1.98.0-beta.2\"\n".utf8).write(to: h.appending(path: ".rustup/settings.toml"))
        clean("rust-versions", h)
        #expect(exists(h, ".rustup/toolchains/1.98.0-beta.2-aarch64-apple-darwin") && !exists(h, ".rustup/toolchains/1.90.0-aarch64-apple-darwin"))
    }

    @Test("A browser's web cache is safe, counted once, and may go while it is open")
    func browsers() throws {
        let h = try home(["Library/Caches/Comet/Default/Cache/a", "Library/Caches/Comet/Default/Code Cache/b",
                          "Library/Caches/Google/Chrome/Default/Cache/c", "Library/Caches/Google/Other/d", "Library/Caches/com.example.app/e"])
        defer { try? fm.removeItem(at: h) }
        let all = DiskScan.scan(home: h)
        #expect(DiskScan.safeIDs(all).contains("browsers"))
        let web = try #require(all.first { $0.id == "browsers" }), rest = try #require(all.first { $0.id == "app-caches" })
        #expect(web.bytes == rest.bytes / 2 * 3)      // three files here, two there
        clean("app-caches", h)
        #expect(exists(h, "Library/Caches/Google/Chrome/Default/Cache/c") && exists(h, "Library/Caches/Comet/Default/Cache/a"))
        #expect(!exists(h, "Library/Caches/Google/Other/d") && !exists(h, "Library/Caches/com.example.app"))
        clean("browsers", h, running: ["Comet", "ai.perplexity.comet"])
        #expect(!exists(h, "Library/Caches/Comet/Default/Cache/a") && !exists(h, "Library/Caches/Google/Chrome/Default/Cache/c"))
    }

    @Test("Prepared program code of an open app waits, its web cache does not")
    func preparedCode() throws {
        let app = "Library/Application Support/Acme"
        let h = try home(["\(app)/Local State", "\(app)/CachedData/v1/a", "\(app)/component_crx_cache/b", "\(app)/Code Cache/js/c"])
        defer { try? fm.removeItem(at: h) }
        clean("inside-apps", h, running: ["Acme"])
        #expect(exists(h, "\(app)/CachedData/v1/a") && exists(h, "\(app)/component_crx_cache/b") && !exists(h, "\(app)/Code Cache/js"))
        // An app under another name shows by the files it has open.
        clean("inside-apps", h, open: .holding(["\(OpenFiles.none.real(h.path))/\(app)/Local State": "Other Name"]))
        #expect(exists(h, "\(app)/CachedData/v1/a"))
        clean("inside-apps", h)
        #expect(!exists(h, "\(app)/CachedData/v1") && !exists(h, "\(app)/component_crx_cache/b"))
    }

    @Test("Rust versions: the default and the ones a folder is set to stay")
    func rust() throws {
        let h = try home(["stable", "1.90.0", "1.96.0", "1.98.1", "my-own"].map { ".rustup/toolchains/\($0)-aarch64-apple-darwin/bin/rustc" })
        defer { try? fm.removeItem(at: h) }
        #expect(row("rust-versions", h) == nil)       // no settings to read: nothing goes
        let settings = "default_toolchain = \"1.98.1-aarch64-apple-darwin\"\n[overrides]\n\"/x\" = \"1.96.0-aarch64-apple-darwin\"\n"
        try Data(settings.utf8).write(to: h.appending(path: ".rustup/settings.toml"))
        #expect(row("rust-versions", h)?.caution != nil)
        clean("rust-versions", h, open: .running(["cargo"]))
        #expect(exists(h, ".rustup/toolchains/1.90.0-aarch64-apple-darwin"))
        clean("rust-versions", h)
        let left = Set(try fm.contentsOfDirectory(atPath: h.appending(path: ".rustup/toolchains").path))
        #expect(left == Set(["stable", "1.96.0", "1.98.1", "my-own"].map { "\($0)-aarch64-apple-darwin" }))
    }

    @Test("npx folders are found in how a program was started, and hidden scripts are noticed")
    func starts() {
        let record = Array("/opt/bin/node\0node\0srv\0PATH=/Users/x/.npm/_npx/0123abcd/node_modules/.bin:/usr/bin\0".utf8)
        #expect(OpenFiles.npxFolders(in: record) == ["/Users/x/.npm/_npx/0123abcd"])
        #expect(OpenFiles.npxFolders(in: Array("/bin/ls\0ls\0/Users/x/.npm/_npx\0".utf8)).isEmpty)
        #expect(OpenFiles.title(executable: "/opt/bin/node", arguments: ["chrome-devtools-mcp"]) == "chrome-devtools-mcp")
        #expect(OpenFiles.title(executable: "/opt/bin/node", arguments: ["npm exec a@1 --x"]) == "npm exec a@1 --x")
        #expect(OpenFiles.title(executable: "/opt/bin/node", arguments: ["node", "/opt/bin/npx", "a"]) != nil)
        #expect(OpenFiles.title(executable: "/opt/bin/node", arguments: ["node", "/Users/x/app/server.js"]) == nil)
        #expect(OpenFiles.title(executable: "/bin/zsh", arguments: ["other"]) == nil)
    }

    @Test("A row that is all in use is shown, and never chosen or counted")
    func allHeld() throws {
        var t = CleanupTarget(id: "a", name: "a", detail: "", paths: [], regenerates: true)
        #expect(!t.isShown)
        t.held = [.init(bytes: 5_000_000, by: "node")]
        #expect(!t.isShown)
        t.held = [.init(bytes: 50_000_000, by: "node")]
        #expect(t.isShown && t.heldBytes == 50_000_000)
        #expect(DiskScan.safeIDs([t]).isEmpty && DiskScan.selectableIDs([t]).isEmpty)
        #expect(!DiskEngine.mustShow([t], agreed: [], schedule: .weekly, due: true))
    }
}
