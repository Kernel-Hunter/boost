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

@Suite("What you unticked stays unticked")
struct UntickedTests {
    private func copy(_ pid: pid_t, id: String) -> Item {
        Item(baseID: "/bin/node", id: id, name: "node", category: .agent, isAppleSoftware: false, pids: [pid],
             rssBytes: 0, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: nil)
    }

    @Test("A second copy starting or ending renames the row, which does not tick it again")
    func renamed() {
        var unticked = Unticked()
        let alone = copy(10, id: "/bin/node"), first = copy(10, id: "/bin/node#10"), second = copy(11, id: "/bin/node#11")
        unticked.add(alone)
        #expect(unticked.contains(first) && unticked.contains(second))
        unticked.remove(second, among: [first, second])
        #expect(unticked.contains(first) && !unticked.contains(second))
        #expect(unticked.contains(alone))
        unticked.remove(alone, among: [alone])
        #expect(!unticked.contains(alone))
    }
}

@Suite("Following up on a quit")
struct QuitFollowUpTests {
    private func copy(_ pid: pid_t?) -> Item {
        Item(baseID: "com.example.a", id: "com.example.a", name: "A", category: .app, isAppleSoftware: false, pids: pid.map { [$0] } ?? [],
             rssBytes: 0, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: pid)
    }

    @Test("Only the copy that was asked to quit is forced, never another one of the same app")
    func sameCopy() {
        #expect(Engine.stillRunning(copy(10), among: [copy(11)]) == nil)
        #expect(Engine.stillRunning(copy(10), among: [copy(11), copy(10)])?.runningAppPID == 10)
        #expect(Engine.stillRunning(copy(nil), among: [copy(nil)]) == nil)
    }
}
