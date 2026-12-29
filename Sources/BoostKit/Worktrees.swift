import Foundation

/// The working copies Claude Code makes under a project's `.claude/worktrees`.
/// Each can hold a whole build, and nobody removes them.
enum Worktrees {
    private static var fm: FileManager { .default }

    /// Every such folder in the places where projects are.
    static func folders(home: URL) -> [URL] {
        func children(_ url: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        }
        let roots = ProjectScan.roots(home: home)
        var seen = Set<String>()
        return (roots + roots.flatMap(children)).map { $0.appending(path: ".claude/worktrees") }
            .filter { fm.fileExists(atPath: $0.path) && seen.insert($0.path).inserted }
            .sorted { $0.path < $1.path }
    }

    /// A worktree has a file named .git that points into the project. A clone has
    /// a folder there, and may be the only copy of its history.
    static func isWorktree(_ path: String) -> Bool { gitFolder(path) != nil }

    private static func gitFolder(_ path: String) -> String? {
        guard let text = try? String(contentsOfFile: path + "/.git", encoding: .utf8), text.hasPrefix("gitdir: ") else { return nil }
        let folder = text.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines)
        return folder.contains("/.git/worktrees/") && fm.fileExists(atPath: folder) ? folder : nil
    }

    /// Nothing in it is only there: no change left to commit, no new file, a
    /// branch that has its commits, not locked, and a day without a commit.
    /// When git cannot say, it is not finished.
    static func isFinished(_ path: String, now: Date = Date()) -> Bool {
        guard let folder = gitFolder(path), !fm.fileExists(atPath: folder + "/locked") else { return false }
        let last = (try? fm.attributesOfItem(atPath: folder + "/logs/HEAD"))?[.modificationDate] as? Date
        guard let last, now.timeIntervalSince(last) > 86_400 else { return false }
        guard let changes = git(path, ["status", "--porcelain", "-z", "--untracked-files=normal", "--ignored=traditional"]), onlyBuilds(changes),
              let branches = git(path, ["for-each-ref", "--contains", "HEAD", "--format=%(refname)", "refs/heads", "refs/remotes"]) else { return false }
        return !branches.isEmpty
    }

    /// What git ignores can still be the only copy, such as a file of settings
    /// or a small database. Only folders a build makes again may be there.
    static func onlyBuilds(_ status: String) -> Bool {
        status.split(separator: "\0").allSatisfy { line in
            guard line.hasPrefix("!! ") else { return false }
            let path = line.dropFirst(3)
            let name = String(path.split(separator: "/").last ?? "")
            return path.hasSuffix("/") ? builds.contains(name) : name == ".DS_Store"
        }
    }
    private static let builds: Set<String> = [
        ".build", "DerivedData", "node_modules", "target", ".next", ".nuxt", ".turbo", ".parcel-cache", ".gradle",
        "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".dart_tool",
    ]

    /// Not /usr/bin/git: without Apple's tools that one opens a window to install them.
    private static let tool = ["/Library/Developer/CommandLineTools/usr/bin/git", "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
                               "/opt/homebrew/bin/git", "/usr/local/bin/git"].first { FileManager.default.isExecutableFile(atPath: $0) }

    private static func git(_ path: String, _ arguments: [String]) -> String? {
        guard let tool else { return nil }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tool)
        // Only reads, and runs nothing the project's own settings name.
        p.arguments = ["--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C", path] + arguments
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let timer = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: timer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        timer.cancel()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
