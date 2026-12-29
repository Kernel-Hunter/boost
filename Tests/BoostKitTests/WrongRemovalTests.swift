import Foundation
import Testing
@testable import BoostKit

/// Each of these once offered, or would have removed, something it must not.
@Suite("Never the wrong thing")
struct WrongRemovalTests {
    private let fm = FileManager.default

    private func app(_ name: String, _ bundle: String?) -> InstalledApp {
        InstalledApp(url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name, matchNames: [name], bundleID: bundle, version: nil, lastUsed: nil, bytes: nil)
    }

    @Test("With a second copy of an app installed, the data both use is not ticked")
    func twins() {
        let found = [Leftover(url: URL(fileURLWithPath: "/Users/x/Library/Containers/net.whatsapp.WhatsApp"), kind: "Containers", bytes: 1)]
        let real = app("WhatsApp", "net.whatsapp.WhatsApp"), copy = app("WhatsApp 2", "net.whatsapp.WhatsApp"), other = app("Chess", "com.apple.Chess")
        #expect(UninstallEngine.ownLeftovers(found, of: copy, among: [real, copy, other]) == [])
        #expect(UninstallEngine.ownLeftovers(found, of: real, among: [real, copy, other]) == [])
        #expect(UninstallEngine.ownLeftovers(found, of: real, among: [real, other]) == found.map(\.id))
    }

    @Test("Choose All leaves out folders where AI tools keep notes, and the question says so")
    func notes() throws {
        var npx = try #require(DiskScan.targets(home: URL(fileURLWithPath: "/Users/x")).first { $0.id == "npx" })
        npx.bytes = 100
        #expect(DiskScan.selectableIDs([npx]).isEmpty)
        #expect(DiskView.question(for: [npx]).contains("notes"))
        #expect(!DiskView.question(for: [npx]).contains("Archives"))
    }

    private func project(_ body: (URL) throws -> Void) throws {
        let root = ProjectScan.canonical(fm.temporaryDirectory).appending(path: "wrong-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        for folder in ["app/src/deep", "app/node_modules/x"] { try fm.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true) }
        for file in ["app/package.json", "app/src/deep/a.js", "app/node_modules/x/i.js"] { try Data(count: 9_000).write(to: root.appending(path: file)) }
        try age(root, 200)
        try body(root)
    }

    private func age(_ root: URL, _ days: Double) throws {
        let old = Date().addingTimeInterval(-days * 86_400)
        for case let url as URL in fm.enumerator(at: root, includingPropertiesForKeys: nil)! { try fm.setAttributes([.modificationDate: old], ofItemAtPath: url.path) }
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: root.path)
    }

    @Test("A project with a file edited deep inside is not called untouched")
    func deepEdit() throws {
        try project { root in
            #expect(ProjectScan.scan(roots: [root], olderThanDays: 90).items.count == 1)
            let item = try #require(ProjectScan.scan(roots: [root], olderThanDays: 90).items.first)
            try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: root.appending(path: "app/src/deep/a.js").path)
            #expect(ProjectScan.scan(roots: [root], olderThanDays: 90).items.isEmpty)
            #expect(ProjectScan.verify(item, roots: [root], olderThanDays: 90) == .tooRecent)
        }
    }

    @Test("A package whose repository is above the folder being scanned is as alive as the repository")
    func gitAbove() throws {
        try project { root in
            try fm.createDirectory(at: root.appending(path: ".git"), withIntermediateDirectories: true)
            try Data().write(to: root.appending(path: ".git/index"))
            #expect(ProjectScan.scan(roots: [root.appending(path: "app")], olderThanDays: 90).items.isEmpty)
        }
    }

    @Test("What is listed can also be moved: its own folder does not count as activity")
    func listedAndMovable() throws {
        try project { root in
            try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-10 * 86_400)], ofItemAtPath: root.appending(path: "app/node_modules").path)
            let item = try #require(ProjectScan.scan(roots: [root], olderThanDays: 90).items.first)
            #expect(ProjectScan.verify(item, roots: [root], olderThanDays: 90) == .ok)
        }
    }

    @Test("A copy in the Trash whose original is elsewhere frees nothing")
    func trashedCopy() throws {
        let root = fm.temporaryDirectory.appending(path: "clone-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = root.appending(path: "a"), copy = root.appending(path: "b")
        try Data((0..<200_000).map { UInt8($0 % 251) }).write(to: file)
        #expect(FolderSize.bytes(of: file) > 0)
        #expect(clonefile(file.path, copy.path, 0) == 0)
        #expect(FolderSize.bytes(of: copy) == 0)
        #expect(DiskScan.wholeSize(of: copy) > 0)
    }

    @Test("Removed so far keeps counting when the list is full")
    func fullLog() {
        var log = CleanLog()
        for _ in 0..<450 { log.add(.init(date: Date(), what: "x", bytes: 2, trashed: false)) }
        #expect(log.entries.count == 400 && log.total == 900)
    }
}
