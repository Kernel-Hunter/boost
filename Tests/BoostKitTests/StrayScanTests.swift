import Testing
import Foundation
import Darwin
@testable import BoostKit

@Suite("Stray scan")
struct StrayScanTests {

    /// The layout KERN_PROCARGS2 returns: argc, the executable path, padding
    /// nulls, then each argument, then the environment.
    private func buffer(_ args: [String], env: [String] = ["SECRET=1"]) -> [UInt8] {
        var argc = Int32(args.count)
        var out = withUnsafeBytes(of: &argc) { Array($0) }
        out += Array("/bin/x".utf8) + [0, 0, 0]
        for s in args + env { out += Array(s.utf8) + [0] }
        return out
    }

    @Test("Arguments are read and the environment is left out")
    func arguments() {
        #expect(StrayScan.parseArguments(buffer(["node", "a b.js", "--x"])) == ["node", "a b.js", "--x"])
    }

    @Test("A short or empty buffer gives no arguments")
    func shortBuffer() {
        #expect(StrayScan.parseArguments([]) == [])
        #expect(StrayScan.parseArguments([9, 0]) == [])
    }

    private func sleeper() throws -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sleep")
        p.arguments = ["30"]
        try p.run()
        return p
    }

    @Test("A pid is only signalled if it is still the process that was listed")
    func reusedPid() throws {
        let p = try sleeper()
        defer { p.terminate() }
        let start = try #require(StrayScan.startSec(of: p.processIdentifier))

        #expect(StrayScan.signal(p.processIdentifier, startSec: start - 100, SIGTERM) == false)
        #expect(p.isRunning)

        #expect(StrayScan.signal(p.processIdentifier, startSec: start, SIGTERM) == true)
        p.waitUntilExit()
        #expect(!p.isRunning)
    }

    @Test("Pid 0 and pid 1 are never signalled")
    func neverInit() {
        #expect(StrayScan.signal(1, startSec: StrayScan.startSec(of: 1) ?? 0, SIGTERM) == false)
        #expect(StrayScan.signal(0, startSec: 0, SIGTERM) == false)
    }

    @Test("launchctl can be read on this Mac")
    func launchctl() {
        #expect(StrayScan.launchdPIDs()?.isEmpty == false)
    }

    /// Resident size leaves out compressed pages, so an idle process looks tiny
    /// exactly when it matters. Activity Monitor shows the footprint.
    @MainActor
    @Test("Memory is the footprint, as Activity Monitor shows it")
    func footprint() throws {
        var usage = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &usage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
            }
        }
        try #require(ok == 0)
        let shown = try #require(SystemScan.sampleProcesses()[getpid()]).rssBytes
        let expected = Double(usage.ri_phys_footprint)
        #expect(abs(Double(shown) - expected) < expected * 0.15)
    }

    /// The kernel reports CPU time in Mach units, not nanoseconds.
    @MainActor
    @Test("A busy process reads as busy")
    func cpuUnits() {
        let sampler = SystemScan.Sampler()
        _ = sampler.sample()
        let end = Date().addingTimeInterval(0.4)
        var x = 0.0
        while Date() < end { x += 1 }
        #expect(x > 0)
        #expect((sampler.sample()[getpid()]?.cpu ?? 0) > 50)
    }

    @Test("Asking launchd again and again leaves no files open")
    func launchctlClosesItsPipes() {
        func openFiles() -> Int { (0..<4096).count { fcntl(Int32($0), F_GETFD) != -1 } }
        let before = openFiles()
        for _ in 0..<60 { _ = StrayScan.launchdPIDs() }
        // Three lists a call, so a leak of one pipe each would be 180.
        #expect(openFiles() - before < 40)
    }
}
