import Foundation
import Testing
@testable import BoostKit

/// Stands in for slow work: known by name, and it never returns by itself.
@inline(never)
func boostTestStuckHere(_ started: DispatchSemaphore, _ go: DispatchSemaphore) -> Int {
    started.signal()
    go.wait()
    return 1
}

@Suite("What a stuck thread was doing")
struct MainThreadTests {
    /// A thread that waits inside `boostTestStuckHere` until `go` is signalled.
    private func stuck() -> (thread: thread_act_t, go: DispatchSemaphore, done: DispatchSemaphore) {
        let started = DispatchSemaphore(value: 0), go = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var port: thread_act_t = 0
        Thread.detachNewThread {
            port = pthread_mach_thread_np(pthread_self())
            _ = boostTestStuckHere(started, go)
            done.signal()
        }
        started.wait()
        // Signalled just before it waits.
        Thread.sleep(forTimeInterval: 0.05)
        return (port, go, done)
    }

    /// For the tests that wait for an answer themselves, where a plain wait is not allowed.
    private func finish(_ done: DispatchSemaphore) { done.wait() }

    @Test("The function it is stuck in is named")
    func named() {
        let (thread, go, done) = stuck()
        let places = StuckThread.places(of: thread)
        go.signal(); done.wait()
        #expect(places.contains { $0.contains("boostTestStuckHere") }, "\(places)")
    }

    @Test("Looking does not stop the thread")
    func goesOn() {
        let (thread, go, done) = stuck()
        for _ in 0..<50 { _ = StuckThread.places(of: thread) }
        go.signal()
        #expect(done.wait(timeout: .now() + 5) == .success)
    }

    @Test("No folder of this Mac is in it, and it is never long")
    func short() {
        let (thread, go, done) = stuck()
        let places = StuckThread.places(of: thread)
        go.signal(); done.wait()
        #expect(!places.isEmpty && places.count <= 14)
        #expect(!places.contains { $0.contains("/") })
    }

    @Test("A thread that is gone gives nothing")
    func gone() {
        #expect(StuckThread.places(of: thread_act_t(MACH_PORT_NULL)).isEmpty)
    }

    @Test("What it was in is looked at during the wait, not after")
    func during() async {
        let (thread, go, done) = stuck()
        let slow = await Problems.ask(thread, lookAfter: 0.1) {
            try? await Task.sleep(for: .seconds(0.6))
            go.signal()
            return "memory"
        }
        finish(done)
        #expect(slow.screen == "memory" && slow.wait >= 0.5)
        #expect(slow.places.contains { $0.contains("boostTestStuckHere") }, "\(slow.places)")
    }

    @Test("A quick answer is not looked at")
    func quick() async {
        let (thread, go, done) = stuck()
        let fast = await Problems.ask(thread, lookAfter: 5) { "disk" }
        go.signal(); finish(done)
        #expect(fast.places.isEmpty && fast.wait < 2)
    }

    @Test("A freeze says how long, where, and in what")
    func text() {
        #expect(Problems.frozen(2.34, on: "memory", in: []) == "Did not answer for 2.3 seconds, on the memory screen")
        #expect(Problems.frozen(2.34, on: "memory", in: ["Boost  a", "AppKit  b"])
                == "Did not answer for 2.3 seconds, on the memory screen\nBoost  a\nAppKit  b")
    }
}
