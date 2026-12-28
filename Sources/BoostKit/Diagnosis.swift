import Foundation

/// Works out what, if anything, is slowing the Mac down, and says it plainly.
///
/// Pure: readings in, findings out. The rules lean toward saying nothing,
/// because naming the wrong app is worse than naming none.
enum Diagnosis {

    struct App {
        let id: String
        let name: String
        let bytes: UInt64
        let cpu: Double          // percent of one core
        let busyReadings: Int    // readings in a row it has been working hard
        let growth: UInt64       // how far its lowest use has crept up
    }

    struct Input {
        var mem: MemStats
        var apps: [App]
        var strayCount: Int
        var strayBytes: UInt64
        var diskFree: UInt64
        var diskTotal: UInt64
        var thermal: ProcessInfo.ThermalState
        var cores: Int
    }

    enum Fix: Equatable {
        case quit(id: String, name: String)
        case pause(id: String, name: String)
        case freeMemory, strays, disk
    }

    struct Finding: Identifiable, Equatable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
        var fix: Fix?
        /// Slowing the Mac now, rather than worth knowing.
        var serious = false
    }

    /// Working hard, as a percent of one core, and for how many readings
    /// before it counts. A build or an export starting is not a fault.
    static let busyCPU = 80.0
    static let busyReadings = 4

    private static let gb: UInt64 = 1_073_741_824

    static func findings(_ now: Input) -> [Finding] {
        var out: [Finding] = []
        let biggest = now.apps.max { $0.bytes < $1.bytes }
        let hardest = now.apps.max { $0.cpu < $1.cpu }

        if now.thermal == .serious || now.thermal == .critical {
            let culprit = hardest.flatMap { $0.cpu >= 50 ? $0 : nil }
            out.append(Finding(
                id: "heat", symbol: "thermometer.high",
                title: "Your Mac is hot, so it is slowing itself down",
                detail: culprit.map { "\($0.name) is working the hardest, at \(fmtCPU($0.cpu, cores: now.cores)) of the processor." }
                    ?? "No single app is to blame. Give it air, and keep it out of the sun.",
                fix: culprit.map { .pause(id: $0.id, name: $0.name) }, serious: true))
        }

        if now.mem.level != .easy {
            // Quitting one app only helps if that app holds a real share.
            let culprit = biggest.flatMap { $0.bytes * 5 >= now.mem.total ? $0 : nil }
            out.append(Finding(
                id: "memory", symbol: "memorychip",
                title: now.mem.level == .tight ? "Memory has run out" : "Memory is getting tight",
                detail: culprit.map {
                    "\($0.name) holds \(fmtBytes($0.bytes)) of your \(fmtBytes(now.mem.total)), more than anything else."
                } ?? "No single app is to blame. Many are holding a little each.",
                fix: culprit.map { .quit(id: $0.id, name: $0.name) } ?? .freeMemory, serious: true))
        }

        if now.diskTotal > 0, now.diskFree < 10 * gb || now.diskFree * 10 < now.diskTotal {
            let serious = now.diskFree < 15 * gb
            out.append(Finding(
                id: "disk", symbol: "internaldrive",
                title: serious ? "Your disk is almost full" : "Your disk is filling up",
                detail: "\(fmtDisk(now.diskFree)) left. macOS needs free space to swap memory and to update.",
                fix: .disk, serious: serious))
        }

        // Already named under heat, so not twice.
        if !out.contains(where: { $0.id == "heat" }),
           let app = now.apps.filter({ $0.busyReadings >= busyReadings }).max(by: { $0.cpu < $1.cpu }) {
            let cores = Int((app.cpu / 100).rounded())
            out.append(Finding(
                id: "cpu-\(app.id)", symbol: "cpu",
                title: cores >= 2 ? "\(app.name) is using \(cores) of \(now.cores) cores"
                                  : "\(app.name) is keeping a core busy",
                detail: "Fine if you asked it to do something. If not, pause it and see what gets faster.",
                fix: .pause(id: app.id, name: app.name),
                serious: app.cpu >= Double(now.cores) * 50))
        }

        if let app = now.apps.filter({ $0.growth >= gb / 2 }).max(by: { $0.growth < $1.growth }) {
            out.append(Finding(
                id: "growth-\(app.id)", symbol: "chart.line.uptrend.xyaxis",
                title: "\(app.name) keeps growing",
                detail: "Up \(fmtBytes(app.growth)) since Boost started watching, and not giving it back. "
                    + "Reopening it usually helps.",
                fix: .quit(id: app.id, name: app.name)))
        }

        if now.strayCount > 0, now.strayBytes >= 100 * 1_048_576 {
            out.append(Finding(
                id: "strays", symbol: "moon.zzz",
                title: now.strayCount == 1 ? "1 leftover process holds \(fmtBytes(now.strayBytes))"
                    : "\(now.strayCount) leftover processes hold \(fmtBytes(now.strayBytes))",
                detail: "Developer tools still running after what started them closed.",
                fix: .strays))
        }

        if now.mem.level == .easy, now.mem.swapUsed >= gb {
            out.append(Finding(
                id: "swap", symbol: "arrow.left.arrow.right",
                title: "\(fmtBytes(now.mem.swapUsed)) of idle memory is parked on disk",
                detail: "macOS moved it there when it was busier. It costs nothing until you go back to those apps."))
        }

        // Serious first, otherwise in the order above.
        return out.filter(\.serious) + out.filter { !$0.serious }
    }

    static func headline(_ found: [Finding]) -> String {
        if let first = found.first, first.serious { return first.title }
        let actionable = found.filter { $0.fix != nil }.count
        switch actionable {
        case 0:  return "Nothing is slowing your Mac down"
        case 1:  return "Nothing urgent, 1 thing worth a look"
        default: return "Nothing urgent, \(actionable) things worth a look"
        }
    }
}

/// How many readings in a row each app has been working hard.
struct BusyStreaks {
    private var counts: [String: Int] = [:]

    mutating func record(_ cpu: [String: Double]) {
        counts = cpu.reduce(into: [:]) { out, app in
            if app.value >= Diagnosis.busyCPU { out[app.key] = (counts[app.key] ?? 0) + 1 }
        }
    }

    subscript(id: String) -> Int { counts[id] ?? 0 }
}
