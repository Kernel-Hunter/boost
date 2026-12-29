import Foundation
import SwiftUI
import AppKit

/// State for the disk tab. Kept apart from `Engine` because the two have
/// nothing to do with each other: one signals processes, this one measures and
/// removes files, and a scan takes seconds where a process sample takes
/// milliseconds.
@MainActor
public final class DiskEngine: ObservableObject {
    public static let shared = DiskEngine()

    @Published public private(set) var targets: [CleanupTarget] = []
    @Published public private(set) var scanning = false
    @Published public private(set) var cleaning = false
    @Published public var selection: Set<String> = []
    @Published public private(set) var lastScan: Date?
    @Published public var report: String?
    @Published public var confirming = false
    /// The overview's own question, about the safe caches only.
    @Published var confirmingSafe = false
    @Published var schedule = CleanSchedule(rawValue: UserDefaults.standard.string(forKey: "cleanSchedule") ?? "") ?? .off {
        didSet {
            UserDefaults.standard.set(schedule.rawValue, forKey: "cleanSchedule")
            // Turned on again later, it shows its list again first.
            if schedule == .off { scheduleRows = [] }
        }
    }
    /// The rows you agreed to. One a later version adds is shown first.
    @Published private var scheduleRows = Set(UserDefaults.standard.stringArray(forKey: "cleanScheduleRows") ?? []) {
        didSet { UserDefaults.standard.set(scheduleRows.sorted(), forKey: "cleanScheduleRows") }
    }
    private var scheduleTimer: Timer?
    /// Docker Desktop's disk image, when there is one. Shown as information
    /// only; nothing in the engine can delete it.
    @Published public private(set) var dockerImage: DiskScan.DockerImage?
    /// Systems for Xcode's Simulator that no simulator uses. A row each, since
    /// only Xcode's own tool can remove them.
    @Published private(set) var simulators: [SimulatorRuntime] = []

    public init(targets: [CleanupTarget] = []) {
        self.targets = targets
    }

    public var selectedTargets: [CleanupTarget] { targets.filter { selection.contains($0.id) } }
    public var selectedBytes: UInt64 { selectedTargets.reduce(0) { $0 + $1.bytes } }
    /// The headline number counts caches only. User data such as Xcode Archives
    /// has its own row and size and is not presented as space to reclaim.
    public var totalBytes: UInt64 { targets.filter { !$0.userData }.reduce(0) { $0 + $1.bytes } }
    /// True when every cache row is ticked. Ticking user data is separate.
    public var allSafeSelected: Bool {
        let safe = DiskScan.selectableIDs(targets)
        return !safe.isEmpty && safe.isSubset(of: selection)
    }

    /// What can go without a second thought.
    var safeBytes: UInt64 { targets.filter { $0.caution == nil }.reduce(0) { $0 + $1.bytes } }

    var safeTargets: [CleanupTarget] { targets.filter { $0.caution == nil && !$0.isEmpty } }

    /// The safe rows with something in them, in use or not.
    var safeRows: [CleanupTarget] { targets.filter { $0.caution == nil && $0.bytes + $0.heldBytes > 0 } }

    /// Safe as well, once the program that has it open is closed.
    var safeHeld: UInt64 { safeRows.reduce(0) { $0 + $1.heldBytes } }

    /// Open apps that keep a good part of it, and can be asked to quit.
    var blockers: [(name: String, bytes: UInt64)] {
        let open = Set(NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != .current && !Guard.isProtected(id: $0.bundleIdentifier ?? "", name: $0.localizedName ?? "")
        }.compactMap(\.localizedName))
        return Self.blockers(in: safeRows, open: open)
    }

    nonisolated static func blockers(in rows: [CleanupTarget], open: Set<String>) -> [(name: String, bytes: UInt64)] {
        Dictionary(rows.flatMap(\.held).map { ($0.by, $0.bytes) }, uniquingKeysWith: +)
            .filter { open.contains($0.key) && $0.value >= 50_000_000 }
            .sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    /// One line for each row, for the question before a clean.
    nonisolated static func list(_ rows: [CleanupTarget]) -> String {
        rows.sorted { $0.bytes + $0.heldBytes > $1.bytes + $1.heldBytes }.map { row in
            if row.bytes == 0 { return "\(row.name): \(fmtSize(row.heldBytes)) in use by \(row.held.first?.by ?? "an open app")" + (row.held.count > 1 ? " and others" : "") }
            var line = "\(row.name): \(fmtSize(row.bytes))"
            if let by = row.held.first?.by, row.heldBytes >= 10_000_000 {
                line += ", and \(fmtSize(row.heldBytes)) in use by \(by)" + (row.held.count > 1 ? " and others" : "")
            }
            return line
        }.joined(separator: "\n")
    }

    /// `quitting`: apps to close first, the normal way, so they can still ask
    /// about unsaved work. One that stays open keeps its cache.
    func cleanSafe(toTrash: Bool, quitting names: [String] = []) {
        // Without quitting anything, only what the question gave a size for.
        let rows = names.isEmpty ? safeTargets : safeRows
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && names.contains($0.localizedName ?? "") }
        guard !apps.isEmpty, !cleaning, !scanning else { clean(rows, toTrash: toTrash); return }
        cleaning = true
        report = "Waiting for \(names.joined(separator: " and ")) to quit…"
        Task {
            for app in apps { app.terminate() }
            for _ in 0..<60 where apps.contains(where: { !$0.isTerminated }) { try? await Task.sleep(for: .milliseconds(250)) }
            // Its helpers close their files a moment later.
            try? await Task.sleep(for: .seconds(1))
            cleaning = false
            clean(rows, toTrash: toTrash)
        }
    }

    // MARK: - Schedule

    private var lastScheduled: Date? {
        get { UserDefaults.standard.object(forKey: "lastScheduledClean") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastScheduledClean") }
    }

    /// The first scheduled clean is shown before it runs. See DiskOverviewView.
    var scheduledCleanWaiting: Bool {
        !cleaning && Self.mustShow(safeTargets, agreed: scheduleRows, schedule: schedule, due: schedule.isDue(last: lastScheduled, now: Date()))
    }

    /// The first time the whole list, when it is due. After that only when there
    /// is a row you have not seen.
    nonisolated static func mustShow(_ safe: [CleanupTarget], agreed: Set<String>, schedule: CleanSchedule, due: Bool) -> Bool {
        schedule != .off && (due || !agreed.isEmpty) && safe.contains { $0.bytes > 0 && !agreed.contains($0.id) }
    }

    func approveSchedule() {
        scheduleRows.formUnion(safeTargets.map(\.id))
        runScheduledClean()
    }

    public func startSchedule() {
        guard scheduleTimer == nil else { return }
        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { DiskEngine.shared.runScheduledClean() }
        }
        scheduleTimer?.tolerance = 600
    }

    /// Safe caches only, to the Trash, never what is in use, and never while
    /// you are choosing something on the Caches screen.
    private func runScheduledClean() {
        guard !scheduleRows.isEmpty, schedule.isDue(last: lastScheduled, now: Date()),
              !scanning, !cleaning, !confirming, !confirmingSafe else { return }
        cleaning = true
        lastScheduled = Date()
        let running = Self.openApps(), agreed = scheduleRows
        Task {
            let result = await Task.detached(priority: .utility) {
                let open = OpenFiles.now()
                let safe = DiskScan.scan(running: running, openFiles: open).filter { $0.caution == nil && agreed.contains($0.id) }
                return DiskScan.clean(safe, running: Self.openApps(), openFiles: .now(), toTrash: true)
            }.value
            CleanHistory.shared.add("Safe caches", bytes: result.trashed, trashed: true, scheduled: true)
            self.cleaning = false
            self.scan()
        }
    }

    public func scan(keepingTicks: Bool = false) {
        guard !scanning else { return }
        scanning = true
        // Only what is ticked now stays. The list can be used while it is read,
        // so the ticks are looked at again at the end, not remembered from here.
        if !keepingTicks { selection = [] }
        let running = Self.openApps()
        Task {
            // Walking every cache directory is seconds of file IO, not
            // microseconds of arithmetic. It does not belong on the main actor.
            async let runtimes = Task.detached(priority: .utility) { SimulatorRuntime.now() }.value
            let (found, docker) = await Task.detached(priority: .utility) {
                (DiskScan.scan(running: running, openFiles: .now()), DiskScan.dockerImage())
            }.value
            self.simulators = await runtimes

            self.targets = found
            self.dockerImage = docker
            // Nothing is ticked for you. This deletes files; opting in should be
            // a decision rather than the default that happens to be on screen.
            // What you ticked before scanning again stays ticked.
            self.selection = selection.intersection(found.filter { !$0.isEmpty }.map(\.id))
            self.lastScan = Date()
            self.scanning = false
        }
    }

    func remove(_ runtime: SimulatorRuntime) {
        guard !cleaning, !scanning else { return }
        cleaning = true
        Task {
            let gone = await Task.detached(priority: .userInitiated) { SimulatorRuntime.remove(runtime) }.value
            if gone { CleanHistory.shared.add("\(runtime.name) Simulator", bytes: runtime.bytes, trashed: false, scheduled: false) }
            say(gone ? "Removed the \(runtime.name) Simulator, \(fmtSize(runtime.bytes))."
                : "The \(runtime.name) Simulator is still there. A simulator may use it now, or Xcode refused.")
            cleaning = false
            scan(keepingTicks: true)
        }
    }

    public func clean(toTrash: Bool = false) {
        clean(selectedTargets, toTrash: toTrash)
    }

    private func clean(_ chosen: [CleanupTarget], toTrash: Bool) {
        guard !chosen.isEmpty, !cleaning, !scanning else { return }
        cleaning = true
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                DiskScan.clean(chosen, running: Self.openApps(), openFiles: .now(), toTrash: toTrash)
            }.value

            var lines: [String] = []
            if result.freed > 0 { lines.append("Freed \(fmtSize(result.freed)).") }
            if result.trashed > 0 {
                lines.append("Moved \(fmtSize(result.trashed)) to the Trash. Empty it to get the space back.")
            }
            if lines.isEmpty { lines.append("Nothing was removed.") }
            if let kept = Self.kept(result.held) { lines.append(kept) }
            // What was in the Trash was listed when it went in.
            let listed = chosen.filter { $0.id != "trash" }
            let what = listed.count == 1 ? listed[0].name : "\(listed.count) caches"
            CleanHistory.shared.add(what, bytes: result.freed - result.emptied, trashed: false)
            CleanHistory.shared.add(what, bytes: result.trashed, trashed: true)
            if !result.failed.isEmpty {
                lines.append("\(result.failed.count) could not be removed.")
            }
            if !result.refused.isEmpty {
                // Should be unreachable: the targets are checked against the
                // same guard by a test. If it ever fires, something changed.
                lines.append("\(result.refused.count) refused by the safety check.")
            }
            self.say(lines.joined(separator: " "))
            self.cleaning = false
            self.scan()          // re-measure rather than assume it all went
        }
    }

    /// Shows a message, then clears it.
    private func say(_ text: String) {
        report = text
        Task {
            try? await Task.sleep(for: .seconds(20))
            if self.report == text { self.report = nil }
        }
    }

    public func toggle(_ target: CleanupTarget) {
        if selection.contains(target.id) { selection.remove(target.id) }
        else { selection.insert(target.id) }
    }

    /// "Select all" ticks the caches. It never ticks user data such as Xcode
    /// Archives; that row is opted into by hand. "Select none" clears everything.
    public func setAll(_ on: Bool) {
        if on { selection.formUnion(DiskScan.selectableIDs(targets)) }
        else { selection = [] }
    }

    /// "Kept 351 MB that Comet is using." Nil when nothing was kept.
    nonisolated static func kept(_ held: [CleanupTarget.Held]) -> String? {
        var each: [String: UInt64] = [:]
        for h in held { each[h.by, default: 0] += h.bytes }
        guard !each.isEmpty else { return nil }
        let names = each.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        let total = fmtSize(each.values.reduce(0, +))
        if names.count == 1 { return "Kept \(total) that \(names[0]) is using." }
        return names.count == 2 ? "Kept \(total) that \(names[0]) and \(names[1]) are using."
            : "Kept \(total) that \(names[0]), \(names[1]) and \(names.count - 2) more are using."
    }

    /// Bundle ids and names of everything open.
    nonisolated private static func openApps() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications
            .flatMap { [$0.bundleIdentifier, $0.localizedName].compactMap { $0 } })
    }
}

#if DEBUG
extension DiskEngine { func sample(_ targets: [CleanupTarget]) { self.targets = targets; lastScan = Date() } }
#endif
