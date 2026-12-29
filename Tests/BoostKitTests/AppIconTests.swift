import Testing
import AppKit
@testable import BoostKit

@Suite("The app icon you choose")
struct AppIconChoiceTests {
    @Test("Every icon in the list has its picture, square and large enough for the Dock", arguments: IconChoice.allCases)
    func pictures(choice: IconChoice) throws {
        let image = try #require(choice.picture)
        let size = try #require(image.representations.first)
        #expect(size.pixelsWide == size.pixelsHigh)
        #expect(size.pixelsWide >= 512)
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
        #expect(IconChoice.standard(edition: "Boost") == .star)
        #expect(IconChoice.standard(edition: "Boost Pro") == .starDark)
    }

    @Test("A stored icon that no longer exists gives the usual one")
    func unknown() {
        #expect(IconChoice.stored("gone", edition: "Boost") == .star)
        #expect(IconChoice.stored(nil, edition: "Boost Pro") == .starDark)
        #expect(IconChoice.stored("bolt", edition: "Boost") == .bolt)
    }

    @Test("The menu bar has its own picture, in one colour so macOS can tint it")
    func menuBar() throws {
        let mark = try #require(IconChoice.menuBarMark)
        #expect(mark.isTemplate)
        #expect(mark.size.height <= 18)
    }
}
