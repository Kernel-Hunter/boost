import Testing
import SwiftUI
@testable import BoostKit

@Suite("Themes and accents")
struct LookTests {
    private func light(_ c: NSColor) -> Double {
        let c = c.usingColorSpace(.sRGB)!
        func f(_ v: CGFloat) -> Double { v <= 0.03928 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
    }
    private func contrast(_ a: NSColor, _ b: NSColor) -> Double {
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test("Black text can be read on every accent", arguments: Accent.allCases)
    func fills(accent: Accent) { #expect(contrast(accent.pair.dark, .black) >= 4.5) }

    @Test("Every accent can be read on every theme, dark and light", arguments: Accent.allCases, Theme.allCases)
    func text(accent: Accent, theme: Theme) {
        #expect(contrast(accent.pair.dark, theme.card(dark: true)) >= 4.5)
        #expect(contrast(accent.pair.light, theme.card(dark: false)) >= 4.5)
    }

    @Test("Each theme and accent is stored under its own name")
    func names() {
        #expect(Set(Theme.allCases.map(\.title)).count == Theme.allCases.count)
        #expect(Set(Accent.allCases.map(\.title)).count == Accent.allCases.count)
    }
}

@Suite("Materials")
struct FinishTests {
    private func light(_ c: NSColor) -> Double {
        let c = c.usingColorSpace(.sRGB)!
        func f(_ v: CGFloat) -> Double { v <= 0.03928 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
    }
    private func contrast(_ a: NSColor, _ b: NSColor) -> Double {
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test("Every pigment can be read on every matte card and ground, and carries black text", arguments: Accent.allCases, Theme.allCases)
    func readable(accent: Accent, theme: Theme) {
        for dark in [true, false] {
            let (ground, card) = theme.paint(dark: dark), ink = dark ? accent.pigment.dark : accent.pigment.light
            #expect(contrast(ink, card) >= 4.5, "\(accent) on a \(theme) card, dark \(dark)")
            #expect(contrast(ink, ground) >= 4.5, "\(accent) on \(theme) ground, dark \(dark)")
            #expect(contrast(card, ground) >= 1.1, "\(theme) cards stand out, dark \(dark)")
        }
        #expect(contrast(accent.pigment.dark, .black) >= 4.5)
    }

    @Test("Glass is what everyone gets until they choose")
    func usual() {
        #expect(Finish.allCases.first == .glass)
        #expect(!Look.matte)
        #expect(Accent.mint.pair.dark == Accent.mint.glow.dark)
        #expect(Key().path(in: CGRect(x: 0, y: 0, width: 90, height: 30)) == Capsule().path(in: CGRect(x: 0, y: 0, width: 90, height: 30)))
    }
}

@Suite("Cloth behind every card")
struct ClothPieceTests {
    private let window = CGSize(width: 1220, height: 760)

    /// The part of the card that has no cloth behind it.
    private func bare(_ card: CGRect) -> CGFloat {
        let tiles = Place.tiles(under: card, in: window)
        let covered = tiles.reduce(CGFloat(0)) { sum, t in
            let part = CGRect(x: CGFloat(t.column) * window.width, y: CGFloat(t.row) * window.height, width: window.width, height: window.height).intersection(card)
            return sum + (part.isNull ? 0 : part.width * part.height)
        }
        return card.width * card.height - covered
    }

    @Test("A card laid out past an edge of the window is covered all the same", arguments: [
        CGRect(x: 218, y: 470, width: 486, height: 273), CGRect(x: 218, y: 720, width: 486, height: 273), CGRect(x: 973, y: 300, width: 330, height: 236),
        CGRect(x: 218, y: 2400, width: 486, height: 273), CGRect(x: 218, y: -100, width: 486, height: 273), CGRect(x: 200, y: 100, width: 900, height: 2600)])
    func covered(card: CGRect) { #expect(abs(bare(card)) < 0.01) }

    @Test("Inside the window it is one piece, as it always was")
    func one() {
        let tiles = Place.tiles(under: CGRect(x: 218, y: 470, width: 486, height: 273), in: window)
        #expect(tiles.count == 1 && tiles.first?.column == 0 && tiles.first?.row == 0)
    }

    @Test("Scrolling keeps the piece, moving sideways takes a new one")
    @MainActor func holds() {
        let place = Place()
        let first = CGRect(x: 973, y: 300, width: 330, height: 236)
        #expect(place.held(first, in: window) == first)
        #expect(place.held(first.offsetBy(dx: 0, dy: -200), in: window) == first)
        let settled = first.offsetBy(dx: -101, dy: 0)
        #expect(place.held(settled, in: window) == settled)
    }
}

@Suite("Full and simple view")
struct DetailTests {
    @Test("Full is what everyone gets until they choose, with every screen in it")
    @MainActor func usual() {
        #expect(Detail.allCases.first == .full)
        #expect(!Look.simple)
        #expect(!AddOns.shown(registered: [], hidden: false).isEmpty)
    }

    @Test("Another build's own screens stay in the simple view, only locked ones go")
    @MainActor func keepsReal() {
        let real = AddOn(id: "live", title: "Live", symbol: "waveform", help: "") { EmptyView() }
        #expect(AddOns.shown(registered: [real], hidden: true).map(\.id) == ["live"])
        #expect(AddOns.shown(registered: [], hidden: true).isEmpty)
    }
}

@Suite("Glass while scrolling")
struct GlassPlaceTests {
    @Test("A card keeps its piece of cloth until it or the window changes size")
    @MainActor func held() {
        let place = Place(), window = CGSize(width: 1000, height: 700)
        let card = CGRect(x: 20, y: 300, width: 400, height: 120)
        #expect(place.held(card, in: window) == card)
        #expect(place.held(card.offsetBy(dx: 0, dy: -250), in: window) == card)
        let wider = CGRect(x: 20, y: 50, width: 500, height: 120)
        #expect(place.held(wider, in: window) == wider)
        #expect(place.held(card, in: CGSize(width: 1200, height: 700)) == card)
    }

    @Test("The button's light rests while you use another window, unless it is working")
    func rests() {
        #expect(HeroGlow.Glow.moves(still: false, busy: false, inUse: true))
        #expect(!HeroGlow.Glow.moves(still: false, busy: false, inUse: false))
        #expect(HeroGlow.Glow.moves(still: false, busy: true, inUse: false))
        #expect(!HeroGlow.Glow.moves(still: true, busy: true, inUse: true))
    }
}
