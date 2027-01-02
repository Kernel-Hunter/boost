import Foundation
import Testing
@testable import BoostKit

/// Other apps answer when they like. Asking them on the main thread made Boost
/// hang with every app that was paused or hung itself.
@Suite("Close = quit")
@MainActor
struct WindowWatcherTests {
    private final class Log { var quit: [String] = [] }

    private func watcher(_ names: [String], _ log: Log, windows: @escaping @Sendable (pid_t) async -> Int?) -> WindowWatcher {
        let w = WindowWatcher()
        w.settleDelay = 0
        w.launchGrace = 0
        w.allowed = { true }
        w.elsewhere = { _ in false }
        w.apps = { names.enumerated().map { i, name in .init(pid: pid_t(i + 1), name: name, quit: { log.quit.append(name) }) } }
        w.windows = windows
        return w
    }

    private func rounds(_ w: WindowWatcher, _ count: Int) async {
        for _ in 0..<count { w.tick(); await w.round?.value }
    }

    @Test("An app that does not answer holds nobody up", .timeLimit(.minutes(1)))
    func hung() async {
        let w = watcher(["Hung"], Log()) { _ in
            await withCheckedContinuation { done in DispatchQueue.global().asyncAfter(deadline: .now() + 1) { done.resume(returning: nil) } }
        }
        let start = ContinuousClock.now
        w.tick()
        #expect(ContinuousClock.now - start < .milliseconds(500))
        let first = w.round
        w.tick()                       // the next second, and it is still waiting
        #expect(w.round == first)      // it does not ask again on top
        await first?.value
        #expect(w.round == nil)
    }

    @Test("An app without a window is quit, the others stay")
    func quits() async {
        let log = Log()
        let w = watcher(["Open", "Closed", "Silent"], log) { [1: 2, 2: 0][$0] }
        await rounds(w, 1)
        #expect(log.quit.isEmpty)      // seen empty once is not yet closed
        await rounds(w, 1)
        #expect(log.quit == ["Closed"])
    }

    @Test("Pinned while the apps are being asked, it stays")
    func pinnedMeanwhile() async {
        let log = Log()
        let w = watcher(["Closed"], log) { _ in 0 }
        await rounds(w, 1)
        let apps = w.apps
        var asked = 0
        w.apps = { asked += 1; return asked == 1 ? apps() : [] }      // pinned after the round began
        await rounds(w, 1)
        #expect(log.quit.isEmpty)
    }

    @Test("No answer in between starts the wait again")
    func silence() async {
        let log = Log()
        let answers = Answers([0, nil, 0])
        let w = watcher(["Slow"], log) { _ in await answers.next() }
        await rounds(w, 3)
        #expect(log.quit.isEmpty)
    }

    private actor Answers {
        private var left: [Int?]
        init(_ left: [Int?]) { self.left = left }
        func next() -> Int? { left.removeFirst() }
    }

    @Test("Switched off while an app is being asked, it quits nothing")
    func switchedOff() async {
        let log = Log()
        let w = watcher(["Closed"], log) { _ in try? await Task.sleep(for: .milliseconds(100)); return 0 }
        await rounds(w, 1)
        w.tick()
        let last = w.round
        w.stop()
        await last?.value
        #expect(log.quit.isEmpty)
    }

    @Test("A program that is not an app with windows is unreadable, and that is no answer")
    func unreadable() async {
        #expect(await OtherWindows.count(of: 1) == nil)
        #expect(await OtherWindows.showsNothing(1) == false)
    }
}
