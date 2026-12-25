import Testing
import Foundation
@testable import BoostKit

/// A stray is a developer process whose parent has gone: the MCP server that
/// outlived its agent, the dev server whose terminal was closed. Getting this
/// wrong means offering to quit something the person is using, so most of these
/// tests are about what must *not* be listed.
@Suite("Stray processes")
struct StrayTests {

    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func proc(
        pid: pid_t = 100, ppid: pid_t = 1, uid: uid_t = 501, age: Int = 3600,
        path: String = "/opt/homebrew/bin/node", args: [String] = ["node", "server.js"],
        tty: Bool = false, launchd: Bool = false
    ) -> StrayProcess {
        StrayProcess(pid: pid, ppid: ppid, uid: uid, startSec: 1_000_000 - age,
                     path: path, args: args, folder: "/Users/x/proj",
                     hasTTY: tty, launchdManaged: launchd)
    }

    private func kind(_ p: StrayProcess) -> StrayKind? {
        Strays.classify(p, uid: 501, now: now)
    }

    @Test("An orphaned node process is a stray")
    func orphanIsListed() {
        #expect(kind(proc()) == .tool)
    }

    @Test("MCP servers, dev servers and agents are told apart")
    func kinds() {
        #expect(kind(proc(args: ["node", "/x/mcp-server-github/index.js"])) == .mcpServer)
        #expect(kind(proc(args: ["node", "/x/node_modules/.bin/vite"])) == .devServer)
        #expect(kind(proc(path: "/usr/local/bin/python3", args: ["python3", "-m", "http.server"])) == .devServer)
        #expect(kind(proc(path: "/Users/x/.local/share/claude/versions/2.1.0",
                          args: ["claude"])) == .agent)
    }

    @Test("A process that still has its parent is left alone")
    func hasParent() {
        #expect(kind(proc(ppid: 4242)) == nil)
    }

    @Test("Another user's process is left alone")
    func otherUser() {
        #expect(kind(proc(uid: 0)) == nil)
    }

    @Test("A process with a terminal is in use")
    func hasTerminal() {
        #expect(kind(proc(tty: true)) == nil)
    }

    @Test("A launchd job, such as a brew service, is meant to be there")
    func launchdJob() {
        #expect(kind(proc(launchd: true)) == nil)
    }

    @Test("Something that just started is not judged yet")
    func tooYoung() {
        #expect(kind(proc(age: 20)) == nil)
    }

    @Test("Helpers inside an app bundle belong to the app")
    func insideApp() {
        #expect(kind(proc(path: "/Applications/Slack.app/Contents/MacOS/node")) == nil)
    }

    @Test("Homebrew's Python runs from Python.app and still counts")
    func pythonApp() {
        let path = "/opt/homebrew/Cellar/python@3.13/3.13.0/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python"
        #expect(kind(proc(path: path, args: ["Python", "worker.py"])) == .tool)
    }

    @Test("System binaries and unknown programs are never listed")
    func unknownAndSystem() {
        #expect(kind(proc(path: "/usr/libexec/trustd", args: ["trustd"])) == nil)
        #expect(kind(proc(path: "/Users/x/bin/mydaemon", args: ["mydaemon"])) == nil)
    }

    @Test("Children are counted inside their stray, not listed twice")
    func tree() {
        let root = proc(pid: 100, args: ["npm", "run", "dev"])
        let child = proc(pid: 101, ppid: 100, args: ["node", "vite"])
        let found = Strays.build([root, child], rss: [100: 10, 101: 30], uid: 501, now: now)
        #expect(found.count == 1)
        #expect(found.first?.pids == [100, 101])
        #expect(found.first?.bytes == 40)
    }

    @Test("Largest first")
    func sorted() {
        let found = Strays.build([proc(pid: 1000), proc(pid: 2000)],
                                 rss: [1000: 5, 2000: 50], uid: 501, now: now)
        #expect(found.map(\.id) == [2000, 1000])
    }

    @Test("launchctl list is parsed, and jobs that are not running are skipped")
    func launchctl() {
        let out = "PID\tStatus\tLabel\n512\t0\thomebrew.mxcl.redis\n-\t0\tcom.apple.idle\n77\t-9\tx\n"
        #expect(Strays.launchdPIDs(fromList: out) == [512, 77])
    }

    @Test("\"mcp\" in a folder name does not make something an MCP server")
    func mcpInFolderOnly() {
        #expect(kind(proc(path: "/Users/x/mcp-notes/bin/mydaemon",
                          args: ["/Users/x/mcp-notes/bin/mydaemon"])) == nil)
        #expect(kind(proc(args: ["node", "/Users/x/mcp-notes/server.js"])) == .tool)
    }

    @Test("MCP servers are recognised by package, module or program name")
    func mcpNames() {
        #expect(kind(proc(args: ["npm", "exec", "@modelcontextprotocol/server-filesystem"])) == .mcpServer)
        #expect(kind(proc(path: "/usr/local/bin/python3", args: ["python3", "-m", "mcp_server_fetch"])) == .mcpServer)
        #expect(kind(proc(args: ["node", "/x/node_modules/@playwright/mcp/cli.js"])) == .mcpServer)
        #expect(kind(proc(path: "/usr/local/bin/github-mcp-server", args: ["github-mcp-server"])) == .mcpServer)
    }

    @Test("The row drops the interpreter's long path, not the arguments")
    func shortCommand() {
        #expect(Strays.shortCommand("/opt/homebrew/Cellar/x/bin/Python -m http.server 8799")
                == "Python -m http.server 8799")
        #expect(Strays.shortCommand("node server.js") == "node server.js")
        #expect(Strays.shortCommand("") == "")
    }

    @Test("A backup or encode that merely names mcp is not an MCP server")
    func mcpArgumentsOfOtherPrograms() {
        for (path, args) in [("/opt/homebrew/bin/rsync", ["rsync", "-a", "/Users/x/mcp-notes/", "nas:b"]),
                             ("/opt/homebrew/bin/ffmpeg", ["ffmpeg", "mcp-talk.mov"])] {
            #expect(kind(proc(path: path, args: args)) == nil)
        }
    }

    @Test("Daemons that manage other work are not strays")
    func selfDaemonisers() {
        #expect(kind(proc(args: ["PM2 v5.3.0: God Daemon (/Users/x/.pm2)"])) == nil)
        #expect(kind(proc(path: "/opt/homebrew/bin/java",
                          args: ["java", "org.gradle.launcher.daemon.bootstrap.GradleDaemon"])) == nil)
    }

    private func build(_ procs: [StrayProcess], keep: Set<String> = []) -> [Stray] {
        Strays.build(procs, rss: [:], uid: 501, now: now, keep: keep)
    }

    @Test("A tree with someone's terminal in it is in use")
    func childWithTerminal() {
        #expect(build([proc(pid: 100), proc(pid: 101, ppid: 100, tty: true)]).isEmpty)
    }

    @Test("Apps, services and kept programs inside a tree are left out, with what they started")
    func protectedChildren() {
        let found = build([
            proc(pid: 100),
            proc(pid: 101, ppid: 100, path: "/Applications/Safari.app/Contents/MacOS/Safari"),
            proc(pid: 102, ppid: 101),
            proc(pid: 103, ppid: 100, launchd: true),
            proc(pid: 104, ppid: 100, path: "/opt/homebrew/bin/redis-server"),
            proc(pid: 105, ppid: 100),
        ], keep: ["/opt/homebrew/bin/redis-server"])
        #expect(found.first?.pids == [100, 105])
    }

    @Test("A program on the Keep list is never listed")
    func kept() {
        #expect(build([proc()], keep: ["/opt/homebrew/bin/node"]).isEmpty)
    }

    @Test("Each process keeps the start time it was listed with")
    func memberStartTimes() {
        let found = build([proc(pid: 100, age: 3600), proc(pid: 101, ppid: 100, age: 600)])
        #expect(found.first?.members.map(\.startSec) == [996_400, 999_400])
    }

    @Test("Service pids are read from a launchd domain listing")
    func domainListing() {
        let out = """
        com.apple.xpc.launchd.domain.system = {
        \ttype = system
        \tservices = {
        \t\t       0      - \tcom.apple.idle
        \t\t     424      - \tcom.apple.runningboardd
        \t\t   26494   (pe) \tcom.example.node
        \t}
        \tendpoints = {
        \t\t     999      - \tnot.a.service
        \t}
        }
        """
        #expect(Strays.launchdPIDs(fromDomain: out) == [424, 26494])
    }

    @Test("A tool that says it is running as a daemon was meant to outlive its terminal")
    func declaredDaemons() {
        #expect(kind(proc(path: "/usr/local/bin/codex",
                          args: ["codex", "app-server", "--listen", "unix://", "--managed-daemon"])) == nil)
        #expect(kind(proc(path: "/usr/local/bin/codex",
                          args: ["codex", "app-server", "daemon", "pid-update-loop"])) == nil)
        #expect(kind(proc(args: ["node", "watcher.js", "--daemon"])) == nil)
        #expect(kind(proc(args: ["node", "/x/daemon-notes/server.js"])) == .tool)
    }
}
