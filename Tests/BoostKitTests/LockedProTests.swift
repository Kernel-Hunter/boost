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

    @Test("Each page explains six things, in words that fit", arguments: ProFeature.allCases)
    func points(feature: ProFeature) {
        #expect(feature.points.count == 6)
        #expect(Set(feature.points.map(\.title)).count == 6)
        for point in feature.points {
            #expect(NSImage(systemSymbolName: point.symbol, accessibilityDescription: nil) != nil, "\(point.symbol)")
            #expect(point.title.count <= 28 && point.detail.count <= 70 && point.detail.hasSuffix("."))
        }
    }

    @Test("The examples are small, and light falls back to dark")
    func examples() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources").standardizedFileURL
        for feature in ProFeature.allCases where feature != .docker {
            for dark in [true, false] {
                let url = try #require(ProExample.url(of: feature, dark: dark, in: folder))
                #expect(try Data(contentsOf: url).count < 40_000)
            }
        }
        #expect(ProExample.url(of: .battery, dark: false, in: folder)?.lastPathComponent == "battery-dark.jpg")
        #expect(ProExample.url(of: .docker, dark: true, in: folder) == nil)
    }
}
