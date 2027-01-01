import Testing
import AppKit
@testable import BoostKit

@Suite("The app icon you choose")
struct AppIconChoiceTests {
    @Test("Every icon has its picture, light and dark, square and large enough for the Dock", arguments: IconChoice.allCases, [false, true])
    func pictures(choice: IconChoice, dark: Bool) throws {
        let image = try #require(choice.picture(dark: dark))
        let size = try #require(image.representations.first)
        #expect(size.pixelsWide == size.pixelsHigh)
        #expect(size.pixelsWide >= 512)
        // The tile itself, just inside its left edge.
        let pixels = NSBitmapImageRep(cgImage: try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil)))
        let tile = try #require(pixels.colorAt(x: pixels.pixelsWide / 8, y: pixels.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(dark ? tile.brightnessComponent < 0.4 : tile.brightnessComponent > 0.7)
    }

    @Test("Dark icons follow the icon style, or else the Mac's appearance")
    func followed() {
        #expect(IconChoice.isDark(style: nil, appearance: "Dark") && !IconChoice.isDark(style: nil, appearance: nil))
        #expect(IconChoice.isDark(style: "ClearAutomatic", appearance: "Dark") && !IconChoice.isDark(style: "ClearAutomatic", appearance: nil))
        #expect(IconChoice.isDark(style: "RegularDark", appearance: nil) && !IconChoice.isDark(style: "TintedLight", appearance: "Dark"))
    }

    @Test("In the clear and tinted styles a chosen icon has no colour, and nothing appears around it")
    func grey() throws {
        #expect(IconChoice.isGrey(style: "ClearAutomatic") && IconChoice.isGrey(style: "TintedDark"))
        #expect(!IconChoice.isGrey(style: nil) && !IconChoice.isGrey(style: "RegularDark"))
        let picture = try #require(IconChoice.mint.picture(dark: true))
        let image = try #require(IconChoice.grey(picture)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let pixels = NSBitmapImageRep(cgImage: image)
        #expect(try #require(pixels.colorAt(x: 1, y: 1)).alphaComponent < 0.05)
        for x in stride(from: 80, to: 430, by: 35) {
            let color = try #require(pixels.colorAt(x: x, y: 256)?.usingColorSpace(.sRGB))
            #expect(color.saturationComponent < 0.06)
        }
    }

    @Test("Without a background unless one is chosen, and then the chosen one")
    func background() throws {
        #expect(IconBackground.stored(nil) == .none && IconBackground.stored("gone") == .none && IconBackground.stored("dark") == .dark)
        #expect(IconBackground.none.isDark(mac: true) == nil)
        #expect(IconBackground.automatic.isDark(mac: true) == true && IconBackground.automatic.isDark(mac: false) == false)
        #expect(IconBackground.light.isDark(mac: true) == false && IconBackground.dark.isDark(mac: false) == true)
        // Beside the middle of the left edge a tile is solid, and the object by itself is not there.
        func alpha(_ background: IconBackground) throws -> CGFloat {
            let picture = try #require(IconChoice.mint.dockPicture(on: background)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let at = picture.width / 8
            return try #require(NSBitmapImageRep(cgImage: picture).colorAt(x: at, y: at + at / 2)).alphaComponent
        }
        #expect(try alpha(.none) < 0.05)
        #expect(try alpha(.dark) > 0.95)
    }

    @Test("Every icon also comes without its tile, with nothing behind it", arguments: IconChoice.allCases)
    func cutouts(choice: IconChoice) throws {
        let image = try #require(choice.cutout)
        let pixels = NSBitmapImageRep(cgImage: try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil)))
        #expect(pixels.pixelsWide >= 200)
        #expect(try #require(pixels.colorAt(x: 1, y: 1)).alphaComponent < 0.05)
    }

    @Test("Names are all different, so a list read aloud makes sense")
    func names() { #expect(Set(IconChoice.allCases.map(\.title)).count == IconChoice.allCases.count) }

    @Test("Boost and Boost Pro start with different icons, so they can be told apart")
    func editions() {
        #expect(IconChoice.standard(edition: "Boost") == .mint)
        #expect(IconChoice.standard(edition: "Boost Pro") == .ocean)
    }

    @Test("A stored icon that no longer exists gives the usual one")
    func unknown() {
        #expect(IconChoice.stored("gone", edition: "Boost") == .mint)
        #expect(IconChoice.stored(nil, edition: "Boost Pro") == .ocean)
        #expect(IconChoice.stored("starDark", edition: "Boost Pro") == .star)
        #expect(IconChoice.stored("bolt", edition: "Boost") == .bolt)
    }

    @Test("The menu bar has its own picture, in one colour so macOS can tint it")
    func menuBar() throws {
        let mark = try #require(IconChoice.menuBarMark)
        #expect(mark.isTemplate)
        #expect(mark.size.height <= 18)
    }

    @Test("The closed app has the chosen icon too, without a tile, and its signature still holds")
    func fileIcon() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "boost-icon-\(UUID().uuidString)")
        let app = home.appending(path: "Small.app"), store = try #require(UserDefaults(suiteName: "boost-icon-test"))
        store.removePersistentDomain(forName: "boost-icon-test")
        defer { try? FileManager.default.removeItem(at: home); store.removePersistentDomain(forName: "boost-icon-test") }
        try FileManager.default.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: app.appending(path: "Contents/MacOS/Small").path)
        try Data(#"<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Small</string><key>CFBundleIdentifier</key><string>boost.test.small</string></dict></plist>"#.utf8)
            .write(to: app.appending(path: "Contents/Info.plist"))
        func codesign(_ arguments: String...) throws -> Int32 {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            task.arguments = arguments + [app.path]
            task.standardError = FileHandle.nullDevice
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus
        }
        #expect(try codesign("--force", "--sign", "-") == 0)

        let picture = try #require(IconChoice.mint.dockPicture(on: .none))
        #expect(FileIcon.give(picture, named: "mint none", to: app, store: store))
        #expect(!FileIcon.give(picture, named: "mint none", to: app, store: store), "already there")
        #expect(FileIcon.give(picture, named: "star none", to: app, store: store), "another choice")
        #expect(try codesign("--verify", "--deep") == 0)

        // DockTile.m finds the picture this way, and has nobody to ask when it is not there.
        let fork = [UInt8](try Data(contentsOf: app.appending(path: "Icon\r/..namedfork/rsrc")))
        func number(_ at: Int) -> Int { fork[at..<at + 4].reduce(0) { $0 << 8 | Int($1) } }
        let start = number(0), size = number(start)
        #expect(NSImage(data: Data(fork[start + 4..<start + 4 + size])) != nil)

        // The hole in the middle of Mint shows what is behind it: nothing.
        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icon.size = NSSize(width: 256, height: 256)
        let pixels = NSBitmapImageRep(cgImage: try #require(icon.cgImage(forProposedRect: nil, context: nil, hints: nil)))
        #expect(try #require(pixels.colorAt(x: pixels.pixelsWide / 2, y: pixels.pixelsHigh / 2)).alphaComponent < 0.05)

        #expect(FileIcon.give(nil, named: "", to: app, store: store))
        #expect(!FileManager.default.fileExists(atPath: app.appending(path: "Icon\r").path))
        #expect(!FileIcon.give(picture, named: "x", to: home.appending(path: "boost"), store: store), "not an app")
    }
}
