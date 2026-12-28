import Foundation
import Testing
@testable import BoostKit

@Suite("Acting on the right app")
@MainActor
struct RowAndKeepTests {
    private func item(_ id: String = "com.example.a", pids: [pid_t] = [10, 11], appPID: pid_t? = 10) -> Item {
        Item(baseID: id, id: id, name: "A", category: .app, isAppleSoftware: false, pids: pids,
             rssBytes: 1_000_000, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: appPID)
    }

    private func row(_ item: Item) -> ItemRow {
        ItemRow(engine: .shared, item: item, largest: 1, selected: false, kept: false, sleeps: false, growth: nil)
    }

    @Test("A row is redrawn when a process behind it is replaced, so its buttons never hit an old one")
    func replacedProcess() {
        #expect(row(item()) == row(item()))
        #expect(row(item()) != row(item(pids: [10, 12])))
        #expect(row(item()) != row(item(appPID: 12)))
    }

    @Test("The diagnosis never suggests quitting an app marked never close")
    func keptApps() {
        let kept = item("com.example.kept"), other = item("com.example.other")
        #expect(Engine.suggestible([kept, other], keepList: ["com.example.kept"]).map(\.id) == ["com.example.other"])
    }
}
