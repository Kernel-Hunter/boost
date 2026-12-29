import AppKit
import Testing
@testable import BoostKit

/// What the scan says about this very Mac. Reads only, and run by hand:
/// `BOOST_DISK_LIVE=1 ./Scripts/test.sh --filter LiveDisk`
@Suite("The disk scan on this Mac", .enabled(if: ProcessInfo.processInfo.environment["BOOST_DISK_LIVE"] != nil))
struct LiveDiskTests {
    @Test("Every row, and what each keeps")
    func rows() {
        let apps = NSWorkspace.shared.runningApplications
        let running = Set(apps.compactMap(\.bundleIdentifier) + apps.compactMap(\.localizedName))
        let started = Date()
        for row in DiskScan.scan(running: running, openFiles: OpenFiles.now()) {
            print("ROW", row.id, fmtBytes(row.bytes), "keeps", row.held.map { "\($0.by) \(fmtBytes($0.bytes))" }.joined(separator: ", "))
        }
        print("ROW took", Date().timeIntervalSince(started))
    }
}
