import Foundation
import Testing
@testable import BoostKit

@Suite("When to look for updates")
struct UpdateTimingTests {
    @Test("Every five minutes, at once if never, and still after the clock was set back")
    func due() {
        let now = Date()
        #expect(Updates.isDue(last: nil, now: now))
        #expect(!Updates.isDue(last: now.addingTimeInterval(-200), now: now))
        #expect(Updates.isDue(last: now.addingTimeInterval(-300), now: now))
        #expect(Updates.isDue(last: now.addingTimeInterval(86_400), now: now))
    }
}
