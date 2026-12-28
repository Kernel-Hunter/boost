import Testing
@testable import BoostKit

@Suite("Processor")
struct ProcessorTests {
    @Test("The share is what was busy between two readings, not since the Mac started")
    func share() {
        let first = CPUTicks(busy: 1_000, idle: 9_000), second = CPUTicks(busy: 1_052, idle: 9_048)
        #expect(CPUTicks.share(from: first, to: second) == 0.52)
    }

    @Test("Counters that wrap around, or two readings at once, do not break it")
    func edges() {
        #expect(CPUTicks.share(from: .init(busy: UInt32.max - 9, idle: 0), to: .init(busy: 40, idle: 50)) == 0.5)
        #expect(CPUTicks.share(from: .init(busy: 5, idle: 5), to: .init(busy: 5, idle: 5)) == nil)
    }

    @Test("The kernel answers")
    func real() throws {
        let now = try #require(CPUTicks.now())
        #expect(now.idle > 0)
    }
}
