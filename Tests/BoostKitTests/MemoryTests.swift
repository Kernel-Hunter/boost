import Testing
@testable import BoostKit

/// The header's job is to stop people "fixing" a Mac that is fine. Cached
/// memory is available memory, and swap can sit there long after it mattered.
@Suite("Memory reading")
struct MemoryTests {

    private func stats(usedGB: Double, totalGB: Double = 16, swapGB: Double = 0,
                       kernel: Int32? = 1) -> MemStats {
        var m = MemStats()
        m.total = UInt64(totalGB * 1_073_741_824)
        m.used = UInt64(usedGB * 1_073_741_824)
        m.swapUsed = UInt64(swapGB * 1_073_741_824)
        m.kernelLevel = kernel
        return m
    }

    @Test("The kernel decides how tight memory is, as in Activity Monitor")
    func kernelDecides() {
        #expect(stats(usedGB: 6, kernel: 1).level == .easy)
        #expect(stats(usedGB: 6, kernel: 2).level == .moderate)
        #expect(stats(usedGB: 6, kernel: 4).level == .tight)
    }

    @Test("Swap left over from earlier does not make a calm Mac look busy")
    func swapAloneIsNotPressure() {
        #expect(stats(usedGB: 4, swapGB: 0.1).level == .easy)
        #expect(stats(usedGB: 10, swapGB: 5).level == .easy)
        #expect(stats(usedGB: 15, swapGB: 2).level == .easy)
    }

    @Test("A calm Mac with little room left is not said to have plenty")
    func calmButFull() {
        #expect(stats(usedGB: 6).statusText == "Plenty of headroom")
        #expect(stats(usedGB: 14).statusText == "Running normally")
        #expect(stats(usedGB: 14, kernel: 2).statusText == "Getting busy")
    }

    @Test("Without a kernel reading, only how full memory is counts")
    func fallback() {
        #expect(stats(usedGB: 6, swapGB: 3, kernel: nil).level == .easy)
        #expect(stats(usedGB: 14, kernel: nil).level == .moderate)
        #expect(stats(usedGB: 15.5, kernel: nil).level == .tight)
    }

    @Test("The live reading has a kernel level")
    func liveLevel() {
        #expect([1, 2, 4].contains(SystemScan.memory().kernelLevel ?? 0))
    }

    @Test("Pressure is a fraction and never exceeds one")
    func pressureIsBounded() {
        #expect(stats(usedGB: 8).pressure == 0.5)
        #expect(stats(usedGB: 32).pressure == 1.0)     // more used than installed: clamp
    }

    @Test("Pressure on a zero-total machine does not divide by zero")
    func pressureHandlesZeroTotal() {
        #expect(MemStats().pressure == 0)
    }
}

@Suite("Byte formatting")
struct ByteFormatTests {

    @Test("Scales to the unit a person would use", arguments: [
        (UInt64(512), "512 B"),
        (UInt64(1_048_576), "1 MB"),
        (UInt64(157_286_400), "150 MB"),
        (UInt64(1_073_741_824), "1.00 GB"),
        (UInt64(3_435_973_836), "3.20 GB"),
    ])
    func formats(bytes: UInt64, expected: String) {
        #expect(fmtBytes(bytes) == expected)
    }

    @Test("Zero reads as zero, not as a blank or a crash")
    func formatsZero() {
        #expect(fmtBytes(0) == "0 B")
    }
}

@Suite("CPU formatting")
struct CPUFormatTests {
    /// The kernel says 100 for one busy core. On ten cores that is a tenth of
    /// the processor, and it has to agree with the Processor card.
    @Test("Shown as a share of the whole processor", arguments: [
        (0.0, "<0.1%"), (0.9, "<0.1%"), (4.0, "0.4%"), (97.0, "9.7%"), (99.6, "10%"), (520.0, "52%"), (1000.0, "100%"),
    ])
    func share(ofOneCore: Double, expected: String) {
        #expect(fmtCPU(ofOneCore, cores: 10) == expected)
    }
}
