import SwiftUI

/// Sends crashes, freezes and figures that cannot be true to the people who make
/// Boost, by itself.
///
/// Three rules. It says so once on the first screen, and sends nothing before
/// that was on screen. One switch in Settings stops it. And a report holds what
/// broke, the version, macOS and the Mac's model: no name, no file, no list of
/// apps, and nothing that ties two reports to the same Mac.
///
/// The address comes from Info.plist (`BoostReportsURL`). A build without one
/// has no reporter at all: no switch, no message, no request.
@MainActor
final class Reports: ObservableObject {
    static let shared = Reports()

    struct Report: Codable, Equatable, Sendable {
        let app, version, macOS, mac, kind, what: String
    }

    /// Named anew when more is sent than was said before, so it is said again first.
    static let toldKey = "reportsToldFigures"

    let address: URL?
    private let store: UserDefaults

    @Published var on: Bool { didSet { store.set(!on, forKey: "reportsOff") } }
    /// The message about it was on screen.
    @Published var told: Bool { didSet { store.set(told, forKey: Self.toldKey) } }
    private var sending = false

    init(address: URL? = Reports.configured, store: UserDefaults = .standard) {
        self.address = address
        self.store = store
        on = !store.bool(forKey: "reportsOff")
        told = store.bool(forKey: Self.toldKey)
    }

    nonisolated static var configured: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "BoostReportsURL") as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
    }

    var working: Bool { address != nil && on && told }
    var mustTell: Bool { address != nil && on && !told }

    /// What has not been sent: crashes and freezes after the last one that was,
    /// each kind of fault once, and never a flood.
    nonisolated static func due(_ problems: [Problem], since: Date, most: Int = 5) -> [Problem] {
        var seen: Set<String> = []
        return Array(problems.filter { $0.kind != .feedback && $0.at > since }
            .filter { seen.insert($0.version + signature($0)).inserted }
            .suffix(most))
    }

    /// Two freezes on one screen in the same part of Boost are one fault, however
    /// long each took and whatever macOS was doing for it.
    nonisolated static func signature(_ problem: Problem) -> String {
        var what = problem.what
        if problem.kind == .freeze {
            let lines = what.split(separator: "\n")
            what = [lines.first, lines.dropFirst().first { $0.hasPrefix("Boost") }].compactMap { $0.map(String.init) }.joined(separator: "\n")
        }
        return what.replacingOccurrences(of: #"[0-9]+(\.[0-9]+)?"#, with: "#", options: .regularExpression)
    }

    nonisolated static func report(_ problem: Problem, app: String, macOS: String, mac: String) -> Report {
        // The service knows crashes and freezes only, so the text says that this is neither.
        let figure = problem.kind == .figure
        return Report(app: app, version: problem.version, macOS: macOS, mac: mac, kind: figure ? "crash" : problem.kind.rawValue,
                      what: String(((figure ? "Not a crash, a figure that cannot be true.\n" : "") + Problems.redact(problem.what)).prefix(3000)))
    }

    /// Quiet either way. What could not be sent is tried at the next start.
    func send(from list: ProblemList = Problems.list, post: (@Sendable (URLRequest) async -> Bool)? = nil) async {
        guard working, !sending, let address else { return }
        sending = true
        defer { sending = false }
        let all = list.all()
        // Nothing from before the message was shown goes out.
        guard let since = store.object(forKey: "reportsSent") as? Date else { return store.set(Date(), forKey: "reportsSent") }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let post = post ?? Self.post
        for problem in Self.due(all, since: since) {
            var request = URLRequest(url: address, timeoutInterval: 15)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.httpBody = try? JSONEncoder().encode(Self.report(problem, app: Edition.name, macOS: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)", mac: Self.model))
            guard await post(request) else { return }
            store.set(problem.at, forKey: "reportsSent")
        }
        if let last = all.last?.at, last > since { store.set(last, forKey: "reportsSent") }
    }

    nonisolated private static let model: String = {
        var model = [CChar](repeating: 0, count: 64), size = 64
        sysctlbyname("hw.model", &model, &size, nil, 0)
        return String(decoding: model.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }()

    @Sendable nonisolated private static func post(_ request: URLRequest) async -> Bool {
        let session = URLSession(configuration: .ephemeral)   // no cookies, no cache
        defer { session.finishTasksAndInvalidate() }
        guard let (_, answer) = try? await session.data(for: request) else { return false }
        // Turned away for good (a 400) is not worth another try.
        return ((answer as? HTTPURLResponse)?.statusCode ?? 500) < 429
    }
}

struct ReportsSetting: View {
    @ObservedObject private var reports = Reports.shared
    var body: some View {
        Section {
            Toggle(isOn: $reports.on) {
                Explained("Report faults by itself", "After a crash, a freeze or a figure that cannot be true, sends what broke, the version, macOS and your Mac's model. "
                          + "Never your name, files or apps.")
            }
        }
    }
}
