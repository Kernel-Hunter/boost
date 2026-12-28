import Testing
@testable import BoostKit

@Suite("Reading pace")
struct EnginePaceTests {
    @Test("Often only while someone is looking, also when started at login")
    @MainActor func pace() {
        #expect(Engine.pace(watching: false, active: true) == 2)
        #expect(Engine.pace(watching: true, active: false) == 2)
        #expect(Engine.pace(watching: false, active: false) == 10)
    }

    @Test("Figures nobody can see are not drawn")
    @MainActor func seen() {
        #expect(Engine.canBeSeen(watching: false, windows: [(titled: true, uncovered: true)]))
        #expect(!Engine.canBeSeen(watching: false, windows: [(titled: true, uncovered: false)]))
        #expect(!Engine.canBeSeen(watching: false, windows: [(titled: false, uncovered: true)]))   // the menu bar item
        #expect(Engine.canBeSeen(watching: true, windows: []))
    }
}
