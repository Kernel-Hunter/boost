import Testing
import AppKit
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
