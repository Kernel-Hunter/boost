import Testing
import Foundation
@testable import BoostKit

/// The dashboard says in one sentence what is slowing the Mac down. A wrong
/// answer sends someone to quit the wrong app, so silence beats a guess.
@Suite("Diagnosis")
struct DiagnosisTests {
    private let gb: UInt64 = 1_073_741_824

    private func app(_ name: String, gb size: Double = 1, cpu: Double = 0, busy: Int = 0,
                     growth: Double = 0) -> Diagnosis.App {
        Diagnosis.App(id: name, name: name, bytes: UInt64(size * 1_073_741_824), cpu: cpu,
                      busyReadings: busy, growth: UInt64(growth * 1_073_741_824))
    }

    private func input(kernel: Int32 = 1, used: Double = 8, swap: Double = 0, apps: [Diagnosis.App] = [],
                       strays: (Int, Double) = (0, 0), diskFree: Double = 300,
                       thermal: ProcessInfo.ThermalState = .nominal) -> Diagnosis.Input {
        var m = MemStats()
        m.total = 16 * gb
        m.used = UInt64(used * 1_073_741_824)
        m.swapUsed = UInt64(swap * 1_073_741_824)
        m.kernelLevel = kernel
        return Diagnosis.Input(mem: m, apps: apps, strayCount: strays.0,
                               strayBytes: UInt64(strays.1 * 1_073_741_824),
                               diskFree: UInt64(diskFree * 1_073_741_824), diskTotal: 1000 * gb,
                               thermal: thermal, cores: 10)
    }

    @Test("A calm Mac has nothing wrong with it")
    func calm() {
        let found = Diagnosis.findings(input(apps: [app("Safari", gb: 5)]))
        #expect(found.isEmpty)
        #expect(Diagnosis.headline(found) == "Nothing is slowing your Mac down")
    }

    @Test("Tight memory names the app holding the most and offers to quit it")
    func tightMemory() {
        let found = Diagnosis.findings(input(kernel: 4, used: 15, apps: [app("Mail"), app("Docker", gb: 6)]))
        #expect(found.first?.title == "Memory has run out")
        #expect(found.first?.detail.contains("Docker uses 6.00 GB") == true)
        #expect(found.first?.fix == .quit(id: "Docker", name: "Docker"))
        #expect(found.first?.serious == true)
    }

    @Test("When no one app stands out, freeing memory is offered instead")
    func spreadOut() {
        let found = Diagnosis.findings(input(kernel: 2, apps: (1...8).map { app("A\($0)") }))
        #expect(found.first?.fix == .freeMemory)
    }

    @Test("One busy reading is a spike; several in a row are a cause")
    func busyApp() {
        #expect(Diagnosis.findings(input(apps: [app("Xcode", cpu: 300, busy: 1)])).isEmpty)
        let found = Diagnosis.findings(input(apps: [app("Xcode", cpu: 300, busy: 5)]))
        #expect(found.first?.title == "Xcode is using 3 of 10 cores")
        #expect(found.first?.fix == .pause(id: "Xcode", name: "Xcode"))
    }

    @Test("Heat comes first and names what is working hardest")
    func heat() {
        let found = Diagnosis.findings(input(kernel: 2, apps: [app("Final Cut", cpu: 500, busy: 1)], thermal: .serious))
        #expect(found.first?.title == "Your Mac is hot, so it is slowing itself down")
        #expect(found.first?.detail.contains("Final Cut") == true)
    }

    @Test("A nearly full disk is serious; a third free is not worth saying")
    func disk() {
        #expect(Diagnosis.findings(input(diskFree: 8)).first?.fix == .disk)
        #expect(Diagnosis.findings(input(diskFree: 8)).first?.serious == true)
        #expect(Diagnosis.findings(input(diskFree: 330)).isEmpty)
    }

    @Test("Leftover processes and growing apps are worth a mention, not an alarm")
    func notices() {
        let found = Diagnosis.findings(input(apps: [app("Slack", gb: 2, growth: 1)], strays: (3, 0.5)))
        #expect(found.map(\.serious) == [false, false])
        #expect(found.contains { $0.fix == .strays })
        #expect(found.contains { $0.fix == .quit(id: "Slack", name: "Slack") })
        #expect(Diagnosis.headline(found) == "Nothing urgent, 2 things worth a look")
    }

    @Test("Old swap on a calm Mac is explained, never blamed")
    func oldSwap() {
        let found = Diagnosis.findings(input(swap: 3))
        #expect(found.count == 1)
        #expect(found.first?.serious == false)
        #expect(found.first?.fix == nil)
        #expect(Diagnosis.headline(found) == "Nothing is slowing your Mac down")
    }

    @Test("An app must stay busy; one calm reading starts the count again")
    func streaks() {
        var streaks = BusyStreaks()
        for _ in 0..<4 { streaks.record(["a": 120, "b": 5]) }
        #expect(streaks["a"] == 4)
        #expect(streaks["b"] == 0)
        streaks.record(["a": 10])
        #expect(streaks["a"] == 0)
    }
}

@Suite("History chart gaps")
struct HistoryGapTests {
    private let start = Date(timeIntervalSince1970: 0)
    private func at(_ readings: [(minute: Double, pressure: Double)]) -> [(slot: Int, pressure: Double)] {
        HistoryChart.bars(readings.map { ChartPoint(date: start.addingTimeInterval($0.minute * 60), pressure: $0.pressure, swapped: false) },
                          start: start, range: .twoHours)
    }

    @Test("There is no bar for the time Boost was not running")
    func gaps() {
        // Two hours in 24 slots is five minutes each.
        #expect(at([(0, 0.5), (6, 0.6), (60, 0.7)]).map(\.slot) == [0, 1, 12])
        #expect(at([]).isEmpty)
    }

    @Test("A bar is as tall as its highest reading, and the newest reading is never dropped")
    func highest() {
        #expect(at([(0, 0.4), (1, 0.6)]).map(\.pressure) == [0.6])
        #expect(at([(120, 0.9)]).map(\.slot) == [23])
        #expect(at([(-5, 0.9)]).isEmpty)
    }
}
