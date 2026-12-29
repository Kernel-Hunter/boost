import Foundation
import Darwin

/// State behind the Left Running tab. Nothing is ticked for you, nothing is
/// signalled without a confirm, and a process that ignores the polite request
/// is reported, not killed, unless you then ask.
@MainActor
public final class StrayEngine: ObservableObject {
    public static let shared = StrayEngine(
        find: {
            // The process table comes from the main actor; launchctl and the
            // per-process reads must not hold the window up.
            let samples = SystemScan.Sampler.strays.sample()
            let keep = Engine.shared.keepList
            return await Task.detached(priority: .userInitiated) {
                StrayScan.strays(samples: samples, keep: keep)
            }.value
        },
        startSec: { StrayScan.startSec(of: $0) },
        send: { StrayScan.signal($0, startSec: $1, $2) },
        grace: .seconds(3))

    struct Survivor: Equatable {
        let pid: pid_t
        let startSec: Int
        let name: String
    }

    @Published private(set) var items: [Stray] = []
    @Published private(set) var selection: Set<pid_t> = []
    @Published private(set) var survivors: [Survivor] = []
    @Published private(set) var quitting = false
    @Published private(set) var hasScanned = false
    @Published var confirming = false
    /// The last scan could not tell what is stray, which is not "nothing is".
    @Published private(set) var checkFailed = false

    private let find: @MainActor () async -> [Stray]?
    private let startSec: (pid_t) -> Int?
    private let send: (pid_t, Int, Int32) -> Bool
    private let grace: Duration

    init(find: @escaping @MainActor () async -> [Stray]?, startSec: @escaping (pid_t) -> Int?,
         send: @escaping (pid_t, Int, Int32) -> Bool, grace: Duration) {
        self.find = find
        self.startSec = startSec
        self.send = send
        self.grace = grace
    }

    var totalBytes: UInt64 { items.reduce(0) { $0 + $1.bytes } }
    var selectedItems: [Stray] { items.filter { selection.contains($0.id) } }
    var selectedBytes: UInt64 { selectedItems.reduce(0) { $0 + $1.bytes } }

    func scan() async {
        guard !RenderMode.sample else { return }
        survivors = survivors.filter { startSec($0.pid) == $0.startSec }
        guard let found = await find() else {
            checkFailed = true
            return
        }
        checkFailed = false
        // A tick only survives if the same process is still there.
        let before = Dictionary(items.map { ($0.id, $0.startSec) }, uniquingKeysWith: { a, _ in a })
        selection = selection.filter { id in
            found.contains { $0.id == id && $0.startSec == before[id] }
        }
        items = found
        hasScanned = true
    }

    func toggle(_ stray: Stray) {
        if selection.contains(stray.id) { selection.remove(stray.id) }
        else { selection.insert(stray.id) }
    }

    func setAll(_ on: Bool) {
        selection = on ? Set(items.map(\.id)) : []
    }

    func quitSelected() async {
        let ticked = selectedItems
        guard !ticked.isEmpty, !quitting else { return }
        quitting = true
        defer { quitting = false }

        // Look again: the list on screen may be minutes old.
        guard let now = await find() else { checkFailed = true; return }
        var asked: [Survivor] = []
        for old in ticked {
            guard let stray = now.first(where: { $0.id == old.id && $0.startSec == old.startSec })
            else { continue }
            // Only what was on screen when it was ticked, each checked against
            // the start time it had then.
            for member in old.members where stray.pids.contains(member.pid) {
                guard startSec(member.pid) == member.startSec,
                      send(member.pid, member.startSec, SIGTERM) else { continue }
                // A paused process cannot act on the request until it is woken.
                _ = send(member.pid, member.startSec, SIGCONT)
                asked.append(Survivor(pid: member.pid, startSec: member.startSec, name: stray.name))
            }
        }
        try? await Task.sleep(for: grace)
        survivors = asked.filter { startSec($0.pid) == $0.startSec }
        selection = []
        await scan()
    }

    func forceQuitSurvivors() async {
        for s in survivors { _ = send(s.pid, s.startSec, SIGKILL) }
        try? await Task.sleep(for: grace)
        survivors = survivors.filter { startSec($0.pid) == $0.startSec }
        await scan()
    }
}

#if DEBUG
extension StrayEngine { func sample(_ items: [Stray]) { self.items = items; hasScanned = true } }
#endif
