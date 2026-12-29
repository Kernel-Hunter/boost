import Foundation
import Testing
@testable import BoostKit

@Suite("Asking to tell a friend")
struct ShareAskTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ n: Double) -> Date { start.addingTimeInterval(n * 86_400) }

    @Test("Only after a week and several days of use")
    func waits() {
        var s = ShareAsk.State()
        #expect(!ShareAsk.isDue(s, now: start))
        for _ in 0..<20 { s = ShareAsk.opened(s, now: start) }
        #expect(s.days == 1)
        #expect(!ShareAsk.isDue(s, now: day(30)))      // opened once, a month ago
        for n in 1...3 { s = ShareAsk.opened(s, now: day(Double(n))) }
        #expect(!ShareAsk.isDue(s, now: day(5)))
        #expect(ShareAsk.isDue(s, now: day(7)))
    }

    @Test("Comes back once, two months later, then never")
    func once() {
        var s = ShareAsk.State()
        for n in 0...8 { s = ShareAsk.opened(s, now: day(Double(n))) }
        s = ShareAsk.later(s, now: day(8))
        #expect(!ShareAsk.isDue(s, now: day(40)) && ShareAsk.isDue(s, now: day(68)))
        s = ShareAsk.later(s, now: day(68))
        #expect(!ShareAsk.isDue(s, now: day(900)))
    }
}
