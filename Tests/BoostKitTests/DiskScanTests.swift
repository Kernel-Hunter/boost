import Testing
import Foundation
@testable import BoostKit

/// This is the suite that matters most in the project. Everything else here
/// fails visibly; a path bug in the cleaner fails by destroying something the
/// user cannot get back, and they find out later.
@Suite("Disk cleaner safety")
struct DiskScanSafetyTests {

    /// A fixed fake home, so these assertions do not depend on whose machine
    /// they run on.
    let home = URL(fileURLWithPath: "/Users/tester")

    private func safe(_ path: String) -> Bool {
        DiskScan.isSafeToDelete(URL(fileURLWithPath: path), home: home)
    }

    // MARK: - Things that must never be touched

    @Test("Refuses the home directory and everything directly in it", arguments: [
        "/Users/tester",
        "/Users/tester/Documents",
        "/Users/tester/Desktop",
        "/Users/tester/Downloads",
        "/Users/tester/Pictures",
        "/Users/tester/Library",
    ])
    func refusesTopLevel(path: String) {
        #expect(!safe(path))
    }

    @Test("Refuses anything outside the home directory", arguments: [
        "/",
        "/System",
        "/Applications",
        "/usr/local",
        "/Library/Caches",              // the *system* cache, not the user's
        "/Users/someone-else/Library/Caches",
        "/tmp",
    ])
    func refusesOutsideHome(path: String) {
        #expect(!safe(path))
    }

    @Test("Refuses user data that merely sits near a cache", arguments: [
        "/Users/tester/Library/Application Support",
        "/Users/tester/Library/Preferences",
        "/Users/tester/Library/Keychains",
        "/Users/tester/Library/Mail",
        "/Users/tester/Library/Messages",
        // Irreplaceable, and exactly what a careless "free up space" feature eats.
        "/Users/tester/Library/Application Support/MobileSync/Backup",
        // Archives are allowed, as an opt-in row. Xcode's other folders are not.
        "/Users/tester/Library/Developer/Xcode/UserData",
        "/Users/tester/Library/Developer/Xcode/Products",
        "/Users/tester/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw",
    ])
    func refusesUserData(path: String) {
        #expect(!safe(path))
    }

    @Test("Refuses a traversal back out of an allowed root", arguments: [
        "/Users/tester/Library/Caches/../../Documents",
        "/Users/tester/Library/Caches/../Preferences",
        "/Users/tester/.Trash/../Documents",
    ])
    func refusesTraversal(path: String) {
        #expect(!safe(path))
    }

    // MARK: - Things that must be allowed

    @Test("Allows the cache roots and their contents", arguments: [
        "/Users/tester/.Trash",
        "/Users/tester/.Trash/old-file.txt",
        "/Users/tester/Library/Caches",
        "/Users/tester/Library/Caches/com.some.app",
        "/Users/tester/Library/Caches/Homebrew/downloads/x.tar.gz",
        "/Users/tester/Library/Logs/SomeApp",
        "/Users/tester/Library/Developer/Xcode/DerivedData/App-abc123",
        "/Users/tester/Library/Developer/CoreSimulator/Caches/dyld",
        "/Users/tester/Library/Developer/Xcode/iOS DeviceSupport/17.0 (21A329)",
        "/Users/tester/Library/Developer/Xcode/watchOS DeviceSupport/10.0",
        "/Users/tester/Library/Developer/Xcode/tvOS DeviceSupport/17.0",
        "/Users/tester/Library/Developer/Xcode/visionOS DeviceSupport/1.0",
        "/Users/tester/Library/Developer/Xcode/Archives/2025-01-01",
        "/Users/tester/.swiftpm/cache/repositories",
        "/Users/tester/.npm/_cacache/index-v5",
        "/Users/tester/.cache/uv/wheels",
        "/Users/tester/.cargo/registry/cache",
        "/Users/tester/.gradle/caches/modules-2",
    ])
    func allowsCaches(path: String) {
        #expect(safe(path))
    }

    /// `.cache` holds plenty besides uv, and none of the rest is ours to judge.
    @Test("Allows only the specific subdirectories claimed, not their parents", arguments: [
        "/Users/tester/.cache",
        "/Users/tester/.cache/some-other-tool",
        "/Users/tester/.cargo",
        "/Users/tester/.npm",
        "/Users/tester/.gradle",
        "/Users/tester/Library/Developer",
        "/Users/tester/Library/Developer/Xcode",
        "/Users/tester/Library/Developer/CoreSimulator",
        "/Users/tester/Library/Developer/CoreSimulator/Devices",
        "/Users/tester/.swiftpm",
        "/Users/tester/.swiftpm/configuration",
    ])
    func refusesUnclaimedSiblings(path: String) {
        #expect(!safe(path))
    }

    // MARK: - Real filesystem behaviour

    /// A symlink inside a cache pointing at real data is the classic way this
    /// kind of tool destroys something. The check has to resolve before judging.
    @Test("A symlink out of a cache is judged by where it lands")
    func symlinkEscapeIsRefused() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "boost-symlink-test-\(UUID().uuidString)")
        let fakeHome = root.appending(path: "home")
        let caches = fakeHome.appending(path: "Library/Caches")
        let documents = fakeHome.appending(path: "Documents")
        try fm.createDirectory(at: caches, withIntermediateDirectories: true)
        try fm.createDirectory(at: documents, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let precious = documents.appending(path: "thesis.txt")
        try "do not delete".write(to: precious, atomically: true, encoding: .utf8)

        let trap = caches.appending(path: "looks-like-cache")
        try fm.createSymbolicLink(at: trap, withDestinationURL: documents)

        // Spelled as a cache path, lands in Documents.
        #expect(!DiskScan.isSafeToDelete(trap, home: fakeHome))
        #expect(fm.fileExists(atPath: precious.path))
    }

    @Test("A real directory inside the cache is allowed")
    func genuineCacheIsAllowed() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "boost-cache-test-\(UUID().uuidString)")
        let fakeHome = root.appending(path: "home")
        let real = fakeHome.appending(path: "Library/Caches/com.example.app")
        try fm.createDirectory(at: real, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        #expect(DiskScan.isSafeToDelete(real, home: fakeHome))
    }
}

@Suite("Disk cleaner behaviour")
struct DiskScanBehaviourTests {

    @Test("A dry run reports a size and removes nothing")
    func dryRunRemovesNothing() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "boost-dry-\(UUID().uuidString)")
        let caches = root.appending(path: "Library/Caches/com.example.app")
        try fm.createDirectory(at: caches, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let file = caches.appending(path: "blob.bin")
        try Data(repeating: 0, count: 64 * 1024).write(to: file)

        #expect(DiskScan.size(of: file) > 0)
        #expect(fm.fileExists(atPath: file.path))
    }

    @Test("Sizing skips symlinks rather than counting what they point at")
    func sizingDoesNotFollowSymlinks() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "boost-size-\(UUID().uuidString)")
        let dir = root.appending(path: "dir")
        let elsewhere = root.appending(path: "elsewhere")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try fm.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data(repeating: 0, count: 512 * 1024).write(to: elsewhere.appending(path: "big.bin"))
        try fm.createSymbolicLink(at: dir.appending(path: "link"), withDestinationURL: elsewhere)

        // The 512 KB lives outside `dir`; following the link would report it here.
        #expect(DiskScan.size(of: dir) < 256 * 1024)
    }

    @Test("Sizing a path that does not exist is zero, not a crash")
    func missingPathIsZero() {
        #expect(DiskScan.size(of: URL(fileURLWithPath: "/no/such/path/anywhere")) == 0)
    }

    @Test("Every advertised target is inside the allowlist it will be checked against")
    func everyTargetPassesItsOwnGuard() {
        for target in DiskScan.targets() {
            for path in target.paths {
                #expect(DiskScan.isSafeToDelete(path),
                        "target \(target.id) lists a path its own safety check refuses: \(path.path)")
            }
        }
    }
}

/// Merely enumerating a TCC-protected cache makes macOS ask the user for access
/// to their media library. A disk cleaner that asks for that is indistinguishable
/// from the ones that deserve suspicion.
@Suite("Protected caches are not opened")
struct DiskScanSkipTests {

    let home = URL(fileURLWithPath: "/Users/tester")

    private func skipped(_ path: String) -> Bool {
        DiskScan.isSkipped(URL(fileURLWithPath: path), home: home)
    }

    @Test("Skips caches that sit behind a privacy prompt", arguments: [
        "/Users/tester/Library/Caches/com.apple.Music",
        "/Users/tester/Library/Caches/com.apple.Music/subdir/file",
        "/Users/tester/Library/Caches/com.apple.iTunes",
        "/Users/tester/Library/Caches/com.apple.AMPLibraryAgent",
        "/Users/tester/Library/Caches/com.apple.Photos",
        "/Users/tester/Library/Caches/com.apple.Safari",
        "/Users/tester/Library/Caches/CloudKit/anything",
    ])
    func skipsProtected(path: String) {
        #expect(skipped(path))
    }

    @Test("Does not skip ordinary caches", arguments: [
        "/Users/tester/Library/Caches/Homebrew",
        "/Users/tester/Library/Caches/pip",
        "/Users/tester/Library/Caches/com.example.app",
        "/Users/tester/Library/Logs/Something",
        "/Users/tester/.Trash/file",
    ])
    func keepsOrdinary(path: String) {
        #expect(!skipped(path))
    }

    /// Matching on a prefix rather than the whole component would take
    /// unrelated directories with it.
    @Test("Matches whole directory names, not prefixes")
    func matchesWholeComponent() {
        #expect(!skipped("/Users/tester/Library/Caches/com.apple.MusicPlayerThing"))
        #expect(!skipped("/Users/tester/Library/Caches/CloudKitten"))
    }
}

/// What a row says it holds and what cleaning it removes must be the same
/// thing, and neither may include work.
@Suite("Disk rows")
struct DiskRowTests {

    private func withHome(_ body: (URL) throws -> Void) throws {
        let home = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: "boost-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try body(home)
    }

    private func put(_ home: URL, _ path: String, kb: Int = 64) throws {
        let url = home.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((0..<kb * 1024).map { _ in UInt8.random(in: 0...255) }).write(to: url)
    }

    private func exists(_ home: URL, _ path: String) -> Bool {
        FileManager.default.fileExists(atPath: home.appending(path: path).path)
    }

    @Test("A cache with its own row is not counted again under Application caches")
    func countedOnce() throws {
        try withHome { home in
            try put(home, "Library/Caches/Homebrew/a")
            try put(home, "Library/Caches/com.example.app/b")
            let found = DiskScan.scan(home: home)
            #expect(found.first { $0.id == "homebrew" }?.bytes == 64 * 1024)
            #expect(found.first { $0.id == "app-caches" }?.bytes == 64 * 1024)
        }
    }

    @Test("Cleaning Application caches leaves the caches that have their own row")
    func cleansOnlyItsOwn() throws {
        try withHome { home in
            try put(home, "Library/Caches/Homebrew/a")
            try put(home, "Library/Caches/com.example.app/b")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "app-caches" })
            let result = DiskScan.clean([row], home: home)
            #expect(result.freed == 64 * 1024)
            #expect(exists(home, "Library/Caches/Homebrew/a"))
            #expect(!exists(home, "Library/Caches/com.example.app"))
        }
    }

    @Test("Local History, the only copy of unsaved edits, is neither counted nor removed")
    func localHistory() throws {
        try withHome { home in
            try put(home, "Library/Caches/JetBrains/IntelliJIdea2026.2/LocalHistory/changes")
            try put(home, "Library/Caches/com.example.app/b")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "app-caches" })
            #expect(row.bytes == 64 * 1024)
            _ = DiskScan.clean([row], home: home)
            #expect(exists(home, "Library/Caches/JetBrains/IntelliJIdea2026.2/LocalHistory/changes"))
        }
    }

    @Test("The cache of an open app is left alone and said to be")
    func openApp() throws {
        try withHome { home in
            try put(home, "Library/Caches/com.example.open/a")
            try put(home, "Library/Caches/com.example.closed/b")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "app-caches" })
            let result = DiskScan.clean([row], home: home, running: ["com.example.open"])
            #expect(result.inUse == ["com.example.open"])
            #expect(exists(home, "Library/Caches/com.example.open/a"))
            #expect(!exists(home, "Library/Caches/com.example.closed"))
        }
    }

    @Test("Open apps are recognised by the folder names they really use", arguments: [
        ("com.google.Chrome", ["com.google.Chrome"]),
        ("Google", ["com.google.Chrome", "Google Chrome"]),
        ("BraveSoftware", ["com.brave.Browser"]),
        ("jetbrains", ["com.jetbrains.intellij"]),
        ("com.example.app.ShipIt", ["com.example.app"]),
        ("com.example.app.helper", ["com.example.App"]),
        ("Firefox", ["org.mozilla.firefox", "Firefox"]),
    ])
    func recognisesOpenApps(folder: String, running: [String]) {
        #expect(DiskScan.belongsToOpenApp(folder, running: Set(running)))
    }

    @Test("A closed app's cache is not mistaken for an open one's", arguments: [
        ("com.google.Chrome", ["com.google.drivefs"]),
        ("com.example.application", ["com.example.app"]),
        ("Spotify", ["com.google.Chrome", "Google Chrome"]),
        ("go", ["com.google.Chrome"]),
    ])
    func closedApps(folder: String, running: [String]) {
        #expect(!DiskScan.belongsToOpenApp(folder, running: Set(running)))
    }

    @Test("What a row says it holds leaves out what cleaning would skip")
    func measuresWhatItCleans() throws {
        try withHome { home in
            try put(home, "Library/Caches/com.example.open/a")
            try put(home, "Library/Caches/com.example.closed/b")
            let found = DiskScan.scan(home: home, running: ["com.example.open"])
            #expect(found.first { $0.id == "app-caches" }?.bytes == 64 * 1024)
        }
    }

    @Test("Browser profiles kept beside the test browsers, with their logins, stay")
    func browserProfiles() throws {
        try withHome { home in
            try put(home, "Library/Caches/ms-playwright/chromium-1200/a")
            try put(home, "Library/Caches/ms-playwright/mcp-chrome-profile/Cookies")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "test-browsers" })
            #expect(row.bytes == 64 * 1024)
            _ = DiskScan.clean([row], home: home)
            #expect(exists(home, "Library/Caches/ms-playwright/mcp-chrome-profile/Cookies"))
            #expect(!exists(home, "Library/Caches/ms-playwright/chromium-1200"))
        }
    }

    @Test("Crash reports stay: without their folder macOS stops writing them")
    func crashReports() throws {
        try withHome { home in
            try put(home, "Library/Logs/DiagnosticReports/App-2026.ips")
            try put(home, "Library/Logs/SomeApp/a.log")
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "logs" })
            #expect(row.bytes == 64 * 1024)
            _ = DiskScan.clean([row], home: home)
            #expect(exists(home, "Library/Logs/DiagnosticReports/App-2026.ips"))
            #expect(!exists(home, "Library/Logs/SomeApp/a.log"))
        }
    }

    @Test("A file linked from two folders is freed once")
    func freedOnce() throws {
        try withHome { home in
            try put(home, "Library/Caches/com.example.a/f")
            try FileManager.default.createDirectory(at: home.appending(path: "Library/Caches/com.example.b"), withIntermediateDirectories: true)
            try FileManager.default.linkItem(at: home.appending(path: "Library/Caches/com.example.a/f"),
                                             to: home.appending(path: "Library/Caches/com.example.b/f"))
            let row = try #require(DiskScan.scan(home: home).first { $0.id == "app-caches" })
            #expect(DiskScan.clean([row], home: home).freed == 64 * 1024)
        }
    }
}
