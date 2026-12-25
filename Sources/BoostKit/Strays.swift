import Foundation

/// A process as seen by the stray finder.
struct StrayProcess: Sendable {
    let pid: pid_t
    let ppid: pid_t
    let uid: uid_t
    let startSec: Int
    let path: String
    let args: [String]
    let folder: String?
    let hasTTY: Bool
    let launchdManaged: Bool
}

enum StrayKind: String, Sendable {
    case agent, mcpServer, devServer, tool

    var title: String {
        switch self {
        case .agent:     return "AI agent"
        case .mcpServer: return "MCP server"
        case .devServer: return "Dev server"
        case .tool:      return "Developer tool"
        }
    }

    var symbol: String {
        switch self {
        case .agent:     return "sparkles"
        case .mcpServer: return "point.3.connected.trianglepath.dotted"
        case .devServer: return "network"
        case .tool:      return "terminal"
        }
    }
}

/// One stray and everything it started.
struct Stray: Identifiable, Equatable, Sendable {
    let id: pid_t
    let startSec: Int
    let kind: StrayKind
    let name: String
    let command: String
    let folder: String?
    let started: Date
    /// The stray and what it started, each with the start time it was listed
    /// with, which is what proves a pid is still the same process.
    let members: [Member]
    let bytes: UInt64

    struct Member: Equatable, Sendable {
        let pid: pid_t
        let startSec: Int
    }
    var pids: [pid_t] { members.map(\.pid) }
}

/// Decides what counts as a stray: a developer process whose parent has gone,
/// with no terminal, that launchd was not asked to keep running. The rules err
/// toward leaving things out, because a wrong row invites quitting work in use.
enum Strays {

    static let minimumAge: TimeInterval = 60

    private static let runtimes: Set<String> = [
        "node", "bun", "deno", "ruby", "java", "npm", "npx", "pnpm", "yarn",
        "uv", "uvx", "tsx", "tsserver", "gopls", "rust-analyzer", "esbuild",
    ]
    private static let agents: Set<String> = ["claude", "codex", "gemini", "aider", "opencode"]
    private static let devServerMarks = [
        "vite", "webpack", "next dev", "nodemon", "http.server", "runserver",
        "uvicorn", "rails server", "esbuild --watch",
    ]
    private static let systemPrefixes = [
        "/System/", "/Library/Apple/", "/bin/", "/sbin/", "/usr/bin/ssh",
        "/usr/libexec/", "/usr/sbin/",
    ]

    static func classify(_ p: StrayProcess, uid: uid_t, now: Date) -> StrayKind? {
        guard p.uid == uid, p.ppid == 1, !p.hasTTY, !p.launchdManaged else { return nil }
        guard now.timeIntervalSince1970 - Double(p.startSec) >= minimumAge else { return nil }
        guard !systemPrefixes.contains(where: p.path.hasPrefix) else { return nil }
        // Helpers inside an app belong to that app. Homebrew's Python is the
        // exception: its real executable lives in a Python.app.
        if p.path.contains(".app/"), !p.path.contains("/Python.app/") { return nil }

        let leaf = (p.path as NSString).lastPathComponent
        guard !Guard.isProtected(id: p.path, name: leaf) else { return nil }

        let arg0 = ((p.args.first ?? "") as NSString).lastPathComponent.lowercased()
        let names = [leaf.lowercased(), arg0]
        let line = p.args.joined(separator: " ").lowercased()
        // These outlive their terminal on purpose and look after other work.
        if line.contains("god daemon") || line.contains("gradledaemon") { return nil }

        if names.contains(where: agents.contains)
            || p.path.contains("/claude/versions/") || line.contains("@anthropic-ai/claude-code") {
            return .agent
        }
        // What a program is given counts only if it is a language runtime: an
        // rsync or ffmpeg job on a file named "mcp" is not a server.
        guard names.contains(where: { runtimes.contains($0) || $0.hasPrefix("python") })
        else { return names.contains { $0.contains("mcp") } ? .mcpServer : nil }
        if runsMCP(p) { return .mcpServer }
        if devServerMarks.contains(where: line.contains) { return .devServer }
        return .tool
    }

    /// Looks for "mcp" in what is being run: the program, the script, module
    /// or package. A project folder that happens to say "mcp" does not count.
    private static func runsMCP(_ p: StrayProcess) -> Bool {
        var targets = [(p.path as NSString).lastPathComponent]
        var rest = p.args.dropFirst().drop { $0.hasPrefix("-") || $0 == "exec" || $0 == "run" }
        if let target = rest.popFirst() {
            if target.hasPrefix("@") {
                targets.append(target)
            } else if let modules = target.range(of: "/node_modules/") {
                targets.append(String(target[modules.upperBound...]))
            } else {
                let parts = target.split(separator: "/").map(String.init)
                targets.append(parts.last ?? target)
                // index.js says nothing; the folder holding it does.
                if let file = parts.last, ["index", "main", "cli"].contains(
                    (file as NSString).deletingPathExtension) {
                    targets += parts.dropLast().reversed()
                        .first { !["dist", "build", "src", "bin", "lib"].contains($0) }
                        .map { [$0] } ?? []
                }
            }
        }
        return targets.contains {
            let name = $0.lowercased()
            return name.contains("mcp") || name.contains("modelcontextprotocol")
        }
    }

    /// Strays with their process trees, largest first. A tree with a terminal
    /// anywhere in it is in use. Apps, launchd jobs, protected and kept programs
    /// inside a tree are left alone, along with what they started.
    static func build(_ procs: [StrayProcess], rss: [pid_t: UInt64], uid: uid_t, now: Date,
                      keep: Set<String> = [], daemons: Set<String> = []) -> [Stray] {
        var children: [pid_t: [pid_t]] = [:]
        var byPID: [pid_t: StrayProcess] = [:]
        for p in procs {
            children[p.ppid, default: []].append(p.pid)
            byPID[p.pid] = p
        }

        func untouchable(_ p: StrayProcess) -> Bool {
            p.uid != uid || p.launchdManaged || keep.contains(p.path) || daemons.contains(p.path)
                || (p.path.contains(".app/") && !p.path.contains("/Python.app/"))
                || Guard.isProtected(id: p.path, name: (p.path as NSString).lastPathComponent)
        }

        var out: [Stray] = []
        // Only direct children of launchd qualify, so no root can sit inside
        // another root's tree.
        for p in procs {
            guard !keep.contains(p.path), !daemons.contains(p.path),
                  let kind = classify(p, uid: uid, now: now) else { continue }
            let tree = SystemScan.descendants(of: p.pid, children: children)
            guard !tree.contains(where: { byPID[$0]?.hasTTY == true }) else { continue }
            let spared = Set(tree.filter { byPID[$0].map(untouchable) ?? true })
            let pids = [p.pid] + SystemScan.descendants(of: p.pid, children: children, stopAt: spared).sorted()
            out.append(Stray(
                id: p.pid, startSec: p.startSec, kind: kind,
                name: name(of: p), command: p.args.joined(separator: " "),
                folder: p.folder, started: Date(timeIntervalSince1970: Double(p.startSec)),
                members: pids.compactMap { byPID[$0].map { .init(pid: $0.pid, startSec: $0.startSec) } },
                bytes: pids.reduce(0) { $0 + (rss[$1] ?? 0) }))
        }
        return out.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }

    /// Programs that LaunchDaemons run as this user. `launchctl list` shows
    /// only the login session's jobs, so these would look unmanaged.
    static func daemonPrograms(in directory: URL, user: String) -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)) ?? []
        return Set(files.compactMap { file -> String? in
            guard let data = try? Data(contentsOf: file),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
                  let job = plist as? [String: Any], job["UserName"] as? String == user
            else { return nil }
            return job["Program"] as? String ?? (job["ProgramArguments"] as? [String])?.first
        })
    }

    /// A short label: the script or module being run, else the program.
    private static func name(of p: StrayProcess) -> String {
        let program = ((p.args.first ?? p.path) as NSString).lastPathComponent
        var rest = p.args.dropFirst()
        if rest.first == "-m", let module = rest.dropFirst().first { return "\(program) \(module)" }
        rest = rest.drop { $0.hasPrefix("-") }
        guard let script = rest.first else { return program }
        return "\(program) \((script as NSString).lastPathComponent)"
    }

    /// The command with the program's folder taken off, so what it was asked
    /// to do is what shows.
    static func shortCommand(_ command: String) -> String {
        var parts = command.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard let program = parts.first, !program.isEmpty else { return command }
        parts[0] = (program as NSString).lastPathComponent
        return parts.joined(separator: " ")
    }

    /// The pids in the output of `launchctl list`.
    static func launchdPIDs(fromList text: String) -> Set<pid_t> {
        Set(text.split(separator: "\n").compactMap { line in
            line.split(separator: "\t").first.flatMap { pid_t($0) }
        })
    }
}
