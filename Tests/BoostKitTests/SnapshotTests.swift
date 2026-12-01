import Testing
import Foundation
@testable import BoostKit

@MainActor
@Suite("Snapshot", .serialized)
struct SnapshotTests {

    @Test func waitUntilReturnsAtOnceWhenAlreadyTrue() {
        #expect(Snapshot.waitUntil(timeout: 1) { true })
    }

    @Test func waitUntilSeesAFlagFlippedLaterOnTheRunLoop() {
        final class Flag { var done = false }
        let flag = Flag()
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in flag.done = true }
        #expect(Snapshot.waitUntil(timeout: 5) { flag.done })
    }

    @Test func waitUntilGivesUpAtTheTimeout() {
        let start = Date()
        #expect(!Snapshot.waitUntil(timeout: 0.3) { false })
        #expect(Date().timeIntervalSince(start) < 2)
    }
}
