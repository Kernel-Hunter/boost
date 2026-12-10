import Testing
import Foundation
@testable import BoostKit

/// Memory for the tracker, so the tests never touch the real defaults.
private final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private var data: Data?
    var store: StarStore {
        StarStore(load: { self.lock.withLock { self.data } },
                  save: { d in self.lock.withLock { self.data = d } })
    }
}

@Suite("Star prompt")
struct StarPromptTests {
    private func launch(_ box: Box) -> StarTracker {
        var t = StarTracker(store: box.store)
        t.recordVisit()
        return t
    }

    @Test("Never due on a first launch, nor after a little use")
    func notOnFirstLaunch() {
        var t = launch(Box())
        #expect(!t.isDue())
        t.addActive(StarRules.activeNeeded - 30, active: true)
        #expect(!t.isDue())
    }

    @Test("Due after about a minute of active use")
    func dueAfterAMinute() {
        var t = launch(Box())
        t.addActive(StarRules.activeNeeded - 1, active: true)
        #expect(!t.isDue())
        t.addActive(1, active: true)
        #expect(t.isDue())
    }

    @Test("Idle time does not count, so a menu bar app left running never asks")
    func idleDoesNotCount() {
        var t = launch(Box())
        t.addActive(StarRules.activeNeeded * 5, active: false)
        #expect(!t.isDue())
    }

    @Test("Due on the third launch, but only after a few seconds of use")
    func thirdLaunch() {
        let box = Box()
        _ = launch(box); _ = launch(box)
        var third = launch(box)
        #expect(!third.isDue())
        third.addActive(StarRules.minActive, active: true)
        #expect(third.isDue())
    }

    @Test("Use is remembered across launches")
    func remembersAcrossLaunches() {
        let box = Box()
        var a = launch(box)
        a.addActive(40, active: true)
        var b = launch(box)
        b.addActive(20, active: true)
        #expect(b.isDue())
    }

    @Test("Once finished it never returns, in this launch or a later one")
    func finishedIsFinal() {
        let box = Box()
        var t = launch(box)
        t.addActive(StarRules.activeNeeded, active: true)
        t.finish()
        #expect(!t.isDue())
        var later = launch(box)
        later.addActive(StarRules.activeNeeded * 3, active: true)
        #expect(later.done)
        #expect(!later.isDue())
    }

    @Test("Remind me later hides it, then it returns after three launches")
    func snoozeByLaunches() {
        let box = Box()
        var t = launch(box)
        t.addActive(StarRules.activeNeeded, active: true)
        let now = Date()
        t.snooze(now: now)
        #expect(t.snoozed && !t.done)
        #expect(!t.isDue(now: now))
        for _ in 1..<StarRules.snoozeVisits { #expect(!launch(box).isDue(now: now)) }
        #expect(launch(box).isDue(now: now))
    }

    @Test("Remind me later also returns after three days")
    func snoozeByDays() {
        var t = launch(Box())
        t.addActive(StarRules.activeNeeded, active: true)
        let now = Date()
        t.snooze(now: now)
        #expect(!t.isDue(now: now.addingTimeInterval(StarRules.snoozeSeconds - 1)))
        #expect(t.isDue(now: now.addingTimeInterval(StarRules.snoozeSeconds)))
    }

    @Test("It is put off only once: a second snooze ends it for good")
    func secondSnoozeEnds() {
        let box = Box()
        var t = launch(box)
        t.snooze()
        t.snooze()
        #expect(t.done)
        #expect(!launch(box).isDue(now: Date().addingTimeInterval(30 * 86_400)))
    }

    @Test("An unreadable record starts again instead of crashing")
    func garbageRecord() {
        let store = StarStore(load: { Data("not json".utf8) }, save: { _ in })
        var t = StarTracker(store: store)
        t.recordVisit()
        #expect(!t.done)
        #expect(!t.isDue())
    }
}
