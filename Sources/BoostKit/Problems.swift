import AppKit

// What went wrong, noted on this Mac by itself. Reports.swift may send crashes
// and freezes on; nothing leaves the Mac from here.

struct Problem: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case crash, freeze, figure, feedback }
    let kind: Kind
    let at: Date
    let version: String
    let what: String
}

/// One problem to a line, the newest last.
struct ProblemList: Sendable {
    let file: URL
    var limit = 50

    func all() -> [Problem] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { try? JSONDecoder().decode(Problem.self, from: Data($0.utf8)) }
    }

    func add(_ problem: Problem) {
        let lines = (all() + [problem]).suffix(limit).compactMap { try? JSONEncoder().encode($0) }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(lines.joined(separator: Data("\n".utf8)) + Data("\n".utf8)).write(to: file, options: .atomic)
    }
}

@MainActor
public final class Problems: ObservableObject {
    static let shared = Problems()
    nonisolated static let list = ProblemList(file: Edition.supportFolder.appending(path: "problems.jsonl"))
    nonisolated static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    /// A crash since the last start that nobody has been told about yet.
    @Published var fresh: Problem?
    private var watch: Task<Void, Never>?

    func start() {
        guard watch == nil else { return }
        let last = UserDefaults.standard.object(forKey: "problemsSeen") as? Date ?? Date()
        UserDefaults.standard.set(Date(), forKey: "problemsSeen")
        let app = ProcessInfo.processInfo.processName
        Task.detached(priority: .utility) {
            let found = Self.crashes(of: app, since: last)
            for crash in found { Self.list.add(crash) }
            await Reports.shared.send()
            if let newest = found.last { await MainActor.run { Problems.shared.fresh = newest } }
        }
        // Asks the main thread to answer every few seconds. The clock used here
        // stops while the Mac sleeps, so a nap is not a freeze.
        let main = pthread_mach_thread_np(pthread_self())
        watch = Task.detached(priority: .utility) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                let answer = await Self.ask(main) {
                    await MainActor.run { TabSelection.shared.addOn ?? TabSelection.shared.tab.rawValue }
                }
                guard let wait = Self.froze(asked: 0, answered: answer.wait) else { continue }
                Self.list.add(Problem(kind: .freeze, at: Date(), version: Self.version,
                                      what: Self.frozen(wait, on: answer.screen, in: answer.places)))
            }
        }
    }

    private static var oddities: Set<String> = []
    /// A figure that cannot be true: noted, and reported like a crash. Once for each until Boost is quit.
    public static func odd(_ what: String) {
        let problem = Problem(kind: .figure, at: Date(), version: version, what: what)
        guard oddities.insert(Reports.signature(problem)).inserted else { return }
        Task.detached(priority: .utility) {
            list.add(problem)
            await Reports.shared.send()
        }
    }

    /// How long the thread took to answer, and what it was in when it took long.
    /// Looked at while it lasts: afterwards nothing shows what it was.
    nonisolated static func ask(_ thread: thread_act_t, lookAfter: TimeInterval = 1.5,
                                _ answer: @Sendable () async -> String) async -> (wait: TimeInterval, screen: String, places: [String]) {
        let asked = ProcessInfo.processInfo.systemUptime
        let look = Task.detached(priority: .userInitiated) { () -> [String] in
            // This clock stands still while the Mac sleeps, like the one above.
            guard (try? await Task.sleep(for: .seconds(lookAfter), clock: .suspending)) != nil, !Task.isCancelled else { return [] }
            return StuckThread.places(of: thread)
        }
        let screen = await answer()
        let wait = ProcessInfo.processInfo.systemUptime - asked
        look.cancel()
        return (wait, screen, await look.value)
    }

    nonisolated static func frozen(_ wait: TimeInterval, on screen: String, in places: [String]) -> String {
        ([String(format: "Did not answer for %.1f seconds, on the %@ screen", wait, screen)] + places).joined(separator: "\n")
    }

    nonisolated static func froze(asked: TimeInterval, answered: TimeInterval) -> TimeInterval? {
        answered - asked >= 2 ? answered - asked : nil
    }

    /// The reports macOS writes when an app crashes.
    nonisolated private static func crashes(of app: String, since: Date) -> [Problem] {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/DiagnosticReports")
        // Earlier versions of Boost removed it when cleaning logs, and macOS does
        // not make it again.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "ips" && $0.lastPathComponent.hasPrefix(app + "-") }
            .compactMap { file -> Problem? in
                guard let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, date > since,
                      let text = try? String(contentsOf: file, encoding: .utf8), let crash = crash(from: text) else { return nil }
                return Problem(kind: .crash, at: date, version: crash.version, what: redact(crash.what))
            }
            .sorted { $0.at < $1.at }
    }

    /// A report is one line about it, then the report itself, both JSON.
    nonisolated static func crash(from text: String) -> Problem? {
        guard let split = text.firstIndex(of: "\n"),
              let head = json(text[..<split]), let body = json(text[split...]),
              head["bug_type"] as? String == "309", let version = head["app_version"] as? String else { return nil }
        let exception = body["exception"] as? [String: Any]
        let images = (body["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        let threads = body["threads"] as? [[String: Any]] ?? []
        let faulting = body["faultingThread"] as? Int ?? 0
        let frames = threads.indices.contains(faulting) ? threads[faulting]["frames"] as? [[String: Any]] ?? [] : []
        let lines = frames.prefix(14).map { frame -> String in
            let index = frame["imageIndex"] as? Int ?? -1
            let place = frame["symbol"] as? String ?? "+\(frame["imageOffset"] as? Int ?? 0)"
            return "\(images.indices.contains(index) ? images[index] : "?")  \(place)"
        }
        let title = "\(exception?["type"] as? String ?? "Unknown") (\(exception?["signal"] as? String ?? "no signal"))"
        return Problem(kind: .crash, at: Date(), version: version, what: ([title] + lines).joined(separator: "\n"))
    }

    nonisolated private static func json(_ text: Substring) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }

    /// Takes the person out of it: their folder, and their name.
    nonisolated static func redact(_ text: String, home: String = NSHomeDirectory()) -> String {
        let name = (home as NSString).lastPathComponent
        var out = text.replacingOccurrences(of: home, with: "~")
        out = out.replacingOccurrences(of: #"/Users/[^/\s]+"#, with: "/Users/…", options: .regularExpression)
        return name.count > 2 ? out.replacingOccurrences(of: name, with: "…") : out
    }
}
