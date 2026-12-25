import Testing
import Foundation
@testable import BoostKit

/// Which processes get signalled is the whole risk of this tab, so the engine
/// takes its view of the system as parameters and the tests watch what it sends.
@MainActor
@Suite("Stray engine")
struct StrayEngineTests {

    private final class Fake: @unchecked Sendable {
        var listed: [Stray] = []
        var alive: Set<pid_t> = []
        var ignoresTerm: Set<pid_t> = []
        var sent: [(pid_t, Int32)] = []
    }

    private func stray(_ id: pid_t, start: Int = 10, pids: [pid_t]? = nil) -> Stray {
        Stray(id: id, startSec: start, kind: .tool, name: "node \(id)", command: "node", folder: nil,
              started: Date(timeIntervalSince1970: 10), members: (pids ?? [id]).map { .init(pid: $0, startSec: start) }, bytes: 100)
    }

    private func engine(_ fake: Fake) -> StrayEngine {
        StrayEngine(
            find: { fake.listed },
            startSec: { fake.alive.contains($0) ? 10 : nil },
            send: { pid, _, sig in
                fake.sent.append((pid, sig))
                if sig == SIGKILL || sig == SIGTERM && !fake.ignoresTerm.contains(pid) { fake.alive.remove(pid) }
                return true
            },
            grace: .zero)
    }

    @Test("Nothing is ticked after a scan")
    func nothingTicked() async {
        let fake = Fake()
        fake.listed = [stray(100)]
        let e = engine(fake)
        await e.scan()
        #expect(e.items.count == 1)
        #expect(e.selection.isEmpty)
    }

    @Test("Only ticked strays are signalled, with their whole tree")
    func onlyTicked() async {
        let fake = Fake()
        fake.listed = [stray(100, pids: [100, 101]), stray(200)]
        fake.alive = [100, 101, 200]
        let e = engine(fake)
        await e.scan()
        e.toggle(e.items[0])
        await e.quitSelected()
        // Asked to stop, then woken in case it was paused.
        #expect(fake.sent.map(\.0) == [100, 100, 101, 101])
        #expect(fake.sent.map(\.1) == [SIGTERM, SIGCONT, SIGTERM, SIGCONT])
        #expect(e.survivors.isEmpty)
    }

    @Test("A stray that ignores the request is reported, not killed")
    func survivor() async {
        let fake = Fake()
        fake.listed = [stray(100)]
        fake.alive = [100]
        fake.ignoresTerm = [100]
        let e = engine(fake)
        await e.scan()
        e.toggle(e.items[0])
        await e.quitSelected()
        #expect(e.survivors.map(\.pid) == [100])
        #expect(!fake.sent.contains { $0.1 == SIGKILL })

        await e.forceQuitSurvivors()
        #expect(fake.sent.last?.1 == SIGKILL)
        #expect(e.survivors.isEmpty)
    }

    @Test("A stray that is gone, or a different process now, is not signalled")
    func replaced() async {
        let fake = Fake()
        fake.listed = [stray(100)]
        fake.alive = [100]
        let e = engine(fake)
        await e.scan()
        e.toggle(e.items[0])
        fake.listed = [stray(100, start: 99)]
        await e.quitSelected()
        #expect(fake.sent.isEmpty)
    }

    @Test("A scan that could not check is not reported as all clear")
    func scanFailed() async {
        let e = StrayEngine(find: { nil }, startSec: { _ in nil }, send: { _, _, _ in false }, grace: .zero)
        await e.scan()
        #expect(e.checkFailed)
        #expect(!e.hasScanned)
    }

    @Test("A survivor that exits later leaves the warning")
    func lateExit() async {
        let fake = Fake()
        fake.listed = [stray(100)]
        fake.alive = [100]
        fake.ignoresTerm = [100]
        let e = engine(fake)
        await e.scan()
        e.toggle(e.items[0])
        await e.quitSelected()
        #expect(!e.survivors.isEmpty)
        fake.alive = []
        fake.listed = []
        await e.scan()
        #expect(e.survivors.isEmpty)
    }

    @Test("A process is signalled with the start time it was listed with")
    func listedStartTime() async {
        let fake = Fake()
        fake.listed = [stray(100)]
        // Now a different process has the number: it says it started at 10, the list said 9.
        fake.listed = [stray(100, start: 9)]
        fake.alive = [100]
        let e = engine(fake)
        await e.scan()
        e.toggle(e.items[0])
        await e.quitSelected()
        #expect(fake.sent.isEmpty)
    }
}
