import Testing
@testable import BoostKit

@MainActor
@Suite("Locked Pro screens")
struct LockedProTests {
    private let real = AddOn(id: "health", title: "Health", symbol: "heart", help: "") { LockedScreen(feature: .health) }

    @Test("Boost by itself shows them all, each with a lock")
    func free() {
        let shown = AddOns.shown(registered: [], hidden: false)
        #expect(shown.map(\.id) == ProFeature.allCases.map(\.rawValue))
        #expect(shown.filter(\.locked).count == shown.count)
    }

    @Test("They can be hidden")
    func hidden() { #expect(AddOns.shown(registered: [], hidden: true).isEmpty) }

    @Test("A build that has the real screens shows only those, with no lock")
    func pro() {
        let shown = AddOns.shown(registered: [real], hidden: false)
        #expect(shown.map(\.id) == ["health"])
        #expect(shown.filter(\.locked).isEmpty)
    }
}
