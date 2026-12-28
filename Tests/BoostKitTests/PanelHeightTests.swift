import Testing
import SwiftUI
import AppKit
@testable import BoostKit

@MainActor
@Suite("Panel height")
struct PanelHeightTests {
    private func height(of content: CGFloat, limit: CGFloat) -> CGFloat {
        NSHostingView(rootView: PanelScroll(limit: limit) { Color.red.frame(width: 300, height: content) }.frame(width: 390)).fittingSize.height
    }

    @Test("A short page takes only the height it needs")
    func short() { #expect(height(of: 200, limit: 600) == 200) }

    @Test("A page taller than the screen stops at the limit and scrolls")
    func tall() { #expect(height(of: 3000, limit: 600) == 600) }

    @Test("What is left for a page keeps the tabs and the footer on the screen")
    func room() {
        #expect(PanelScroll<EmptyView>.room(on: 945) + 170 <= 945)
        #expect(PanelScroll<EmptyView>.room(on: 300) >= 240)
    }
}
