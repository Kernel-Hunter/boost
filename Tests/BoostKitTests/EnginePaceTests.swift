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
}
