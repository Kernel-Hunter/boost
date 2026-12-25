import Testing
@testable import BoostKit

@Suite("Memory bar")
struct MemorySegmentTests {

    private func stats(used: UInt64, wired: UInt64, compressed: UInt64, cached: UInt64) -> MemStats {
        var m = MemStats()
        m.total = 16_000
        m.used = used
        m.wired = wired
        m.compressed = compressed
        m.cached = cached
        return m
    }

    private func bytes(_ m: MemStats) -> [MemSegment.Kind: UInt64] {
        Dictionary(uniqueKeysWithValues: m.segments.map { ($0.kind, $0.bytes) })
    }

    @Test("The parts are what they say they are")
    func parts() {
        let s = bytes(stats(used: 10_000, wired: 3_000, compressed: 2_000, cached: 4_000))
        #expect(s == [.app: 5_000, .wired: 3_000, .compressed: 2_000, .cached: 4_000, .free: 0, .other: 2_000])
    }

    /// The kernel's counts overlap, so cached alone can exceed what is left.
    @Test("The parts always add up to the installed memory")
    func sums() {
        for m in [stats(used: 10_000, wired: 3_000, compressed: 2_000, cached: 9_000),
                  stats(used: 17_000, wired: 3_000, compressed: 2_000, cached: 1_000),
                  stats(used: 1_000, wired: 3_000, compressed: 2_000, cached: 0)] {
            #expect(m.segments.reduce(0) { $0 + $1.bytes } == m.total)
        }
    }

    @Test("Memory is counted the way Activity Monitor counts it")
    func activityMonitor() {
        let m = SystemScan.memStats(total: 16_000, page: 1, free: 500, speculative: 100, wired: 3_000,
                                    compressor: 2_000, internalPages: 6_000, external: 3_000, purgeable: 1_000)
        #expect(m.used == 10_000)    // app 5,000 + wired 3,000 + compressed 2,000
        #expect(m.cached == 4_000)
        #expect(m.free == 400)
        let s = bytes(m)
        #expect(s[.free] == 400)
        #expect(s[.other] == 1_600)
    }
}
