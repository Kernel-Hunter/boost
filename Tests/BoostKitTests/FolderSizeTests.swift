import Testing
import Foundation
@testable import BoostKit

/// The size shown is a promise about what a clean gives back, so it has to
/// match what the disk holds: hidden files in, links once, copies once.
@Suite("Folder size")
struct FolderSizeTests {

    private func withFolder(_ body: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "boost-size-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(dir)
    }

    private func write(_ url: URL, kb: Int) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var bytes = [UInt8](repeating: 0, count: kb * 1024)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        try Data(bytes).write(to: url)
    }

    @Test("Counts every file, hidden ones and deep ones too")
    func everything() throws {
        try withFolder { dir in
            try write(dir.appending(path: "a"), kb: 64)
            try write(dir.appending(path: ".hidden/b"), kb: 64)
            try write(dir.appending(path: "x/y/z/c"), kb: 64)
            #expect(FolderSize.bytes(of: dir) == 192 * 1024)
        }
    }

    @Test("A folder with hundreds of files is read to the end")
    func manyFiles() throws {
        try withFolder { dir in
            for i in 0..<1500 { try write(dir.appending(path: "n\(i % 7)/file-with-a-longish-name-\(i)"), kb: 4) }
            #expect(FolderSize.bytes(of: dir) == 1500 * 4096)
        }
    }

    @Test("A hard link is counted once, and once across folders in one scan")
    func hardLinks() throws {
        try withFolder { dir in
            try write(dir.appending(path: "one/a"), kb: 64)
            try FileManager.default.createDirectory(at: dir.appending(path: "two"), withIntermediateDirectories: true)
            try FileManager.default.linkItem(at: dir.appending(path: "one/a"), to: dir.appending(path: "two/b"))
            #expect(FolderSize.bytes(of: dir) == 64 * 1024)
            let seen = FolderSize.LinkSet()
            let sum = FolderSize.bytes(of: dir.appending(path: "one"), links: seen)
                + FolderSize.bytes(of: dir.appending(path: "two"), links: seen)
            #expect(sum == 64 * 1024)
        }
    }

    @Test("Copies that share their blocks count as one")
    func clones() throws {
        try withFolder { dir in
            try write(dir.appending(path: "a"), kb: 256)
            #expect(clonefile(dir.appending(path: "a").path, dir.appending(path: "b").path, 0) == 0)
            #expect(FolderSize.bytes(of: dir) == 256 * 1024)
        }
    }

    @Test("Links are not followed, and skipped folders are not opened")
    func linksAndSkips() throws {
        try withFolder { dir in
            try write(dir.appending(path: "in/a"), kb: 16)
            try write(dir.appending(path: "in/private/b"), kb: 64)
            try write(dir.appending(path: "out/big"), kb: 512)
            try FileManager.default.createSymbolicLink(at: dir.appending(path: "in/link"),
                                                       withDestinationURL: dir.appending(path: "out"))
            #expect(FolderSize.bytes(of: dir.appending(path: "in")) { $0.hasSuffix("/private") } == 16 * 1024)
        }
    }

    @Test("A file gives its own size; something missing gives none")
    func fileAndMissing() throws {
        try withFolder { dir in
            try write(dir.appending(path: "a"), kb: 32)
            #expect(FolderSize.bytes(of: dir.appending(path: "a")) == 32 * 1024)
            #expect(FolderSize.bytes(of: dir.appending(path: "nope")) == 0)
        }
    }

    @Test("Space still held by a copy or link elsewhere is not promised")
    func sharedOutside() throws {
        try withFolder { dir in
            try write(dir.appending(path: "cache/a"), kb: 256)
            try write(dir.appending(path: "cache/b"), kb: 64)
            try FileManager.default.createDirectory(at: dir.appending(path: "project"), withIntermediateDirectories: true)
            #expect(clonefile(dir.appending(path: "cache/a").path, dir.appending(path: "project/a").path, 0) == 0)
            #expect(FolderSize.bytes(of: dir.appending(path: "cache")) == 64 * 1024)
            try FileManager.default.linkItem(at: dir.appending(path: "cache/b"), to: dir.appending(path: "project/b"))
            #expect(FolderSize.bytes(of: dir.appending(path: "cache")) == 0)
        }
    }
}
