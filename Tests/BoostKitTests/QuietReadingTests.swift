import Foundation
import Testing
@testable import BoostKit

/// Figures tick on every second. Read on the main thread they dropped frames.
@Suite("Reading in the background", .serialized)
@MainActor
struct QuietReadingTests {
    private func item(_ name: String, _ category: BoostKit.Category = .app) -> Item {
        Item(baseID: "test.\(name)", id: "test.\(name)", name: name, category: category, isAppleSoftware: false, pids: [],
             rssBytes: 1, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: nil)
    }

    @Test("A quiet reading gives the same kind of list")
    func arrives() async throws {
        let engine = Engine()
        engine.items = []
        let before = engine.readings
        engine.refreshQuietly()
        #expect(engine.readings == before, "it must not hold up the caller")
        for _ in 0..<200 where engine.readings == before { try await Task.sleep(for: .milliseconds(20)) }
        #expect(engine.readings > before)
        #expect(engine.items.contains { $0.pids.contains(getpid()) })
    }

    @Test("A reading started before you paused or closed something is dropped")
    func overtaken() async throws {
        let engine = Engine()
        engine.refreshQuietly()
        engine.refresh()
        let after = engine.readings
        try await Task.sleep(for: .milliseconds(400))
        #expect(engine.readings <= after + 1)   // the half-second second look may come in
        engine.items = [item("marker")]
        #expect(engine.visibleItems.map(\.name) == ["marker"])
    }

    @Test("Figures wait while you scroll, but not for ever")
    func scrolling() {
        let scroll = Scrolling.shared, start = Date().addingTimeInterval(1000)
        defer { scroll.moved(at: .distantPast) }
        #expect(!scroll.holds(at: start))
        for i in 0...20 { scroll.moved(at: start.addingTimeInterval(Double(i) / 10)) }
        #expect(scroll.holds(at: start.addingTimeInterval(2.1)))
        #expect(!scroll.holds(at: start.addingTimeInterval(2.4)), "it stopped")
        for i in 21...40 { scroll.moved(at: start.addingTimeInterval(Double(i) / 10)) }
        #expect(!scroll.holds(at: start.addingTimeInterval(4.05)), "long enough")
    }

    @Test("The list follows new items, a search and the system switch")
    func followed() {
        let engine = Engine()
        let shown = engine.showSystem
        defer { engine.showSystem = shown }
        engine.showSystem = false
        engine.items = [item("Alpha"), item("Beta"), item("daemon", .system)]
        #expect(engine.visibleItems.map(\.name) == ["Alpha", "Beta"])
        engine.search = "bet"
        #expect(engine.visibleItems.map(\.name) == ["Beta"])
        engine.search = ""
        engine.showSystem = true
        #expect(engine.visibleItems.count == 3)
        engine.items = []
        #expect(engine.visibleItems.isEmpty)
    }
}
