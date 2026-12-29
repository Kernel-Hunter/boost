import AppKit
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

    @Test("Each page has a few short lines", arguments: ProFeature.allCases)
    func points(feature: ProFeature) {
        #expect((4...6).contains(feature.points.count) && Set(feature.points).count == feature.points.count)
        #expect(feature.points.allSatisfy { $0.count <= 40 && !$0.hasSuffix(".") })
    }

    @Test("The examples are there and small")
    func examples() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources").standardizedFileURL
        for feature in ProFeature.allCases where feature != .docker {
            let url = try #require(ProExample.url(of: feature, in: folder))
            #expect(try Data(contentsOf: url).count < 40_000)
        }
        #expect(ProExample.url(of: .docker, in: folder) == nil)
    }
}
