import AppKit
import SwiftUI
import Testing
@testable import BoostKit

@Suite("The warning card on Memory")
@MainActor
struct DiagnosisCardTests {
    /// The room the row asks for when it is offered `width`.
    private func size(of name: String, width: CGFloat) -> CGSize {
        let finding = Diagnosis.Finding(id: "app", symbol: "memorychip", title: "\(name) holds a quarter of your memory",
                                        detail: "3.40 GB in 24 processes.", fix: .quit(id: "x", name: name))
        let host = NSHostingController(rootView: DiagnosisCard(engine: .shared).row(finding, leads: false))
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }

    /// A command line for a name made its button wider than the window. The card
    /// grew with it and pushed the whole page under the sidebar.
    @Test("A program with a very long name does not make the card wider than the page")
    func longName() {
        let long = "npm exec @modelcontextprotocol/server-sequential-thinking --config /Users/someone/Projects/a-long-folder-name/settings.json --verbose --port 41237"
        let row = size(of: long, width: 700)
        #expect(row.width <= 700)
        #expect(row.height < 90)
        #expect(size(of: "Safari", width: 700).width <= 700)
    }
}
