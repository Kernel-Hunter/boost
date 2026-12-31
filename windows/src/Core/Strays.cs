using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace Boost
{
    /// <summary>A process as seen by the stray finder.</summary>
    public sealed class StrayProcess
    {
        public int Pid;
        public int Ppid;
        /// <summary>
        /// Windows never re-parents: a child keeps its parent's number after the
        /// parent has gone, and that number is handed out again. So "orphan" is
        /// worked out by the scanner from start times and passed in here.
        /// </summary>
        public bool Orphan;
        public bool Mine;
        public long Start;              // FILETIME, UTC
        public string Path = "";
        public string[] Args = new string[0];
        public string Folder;
        /// <summary>Attached to a console somebody can still see.</summary>
        public bool HasTerminal;
        /// <summary>Owns a window on screen, so it is an app and not a leftover.</summary>
        public bool HasWindow;
        /// <summary>Run by the service manager.</summary>
        public bool Service;
    }

    public enum StrayKind { Agent, McpServer, DevServer, Tool }

    public struct ProcessKey : IEquatable<ProcessKey>
    {
        public readonly int Pid;
        public readonly long Start;
        public ProcessKey(int pid, long start) { Pid = pid; Start = start; }
        public bool Equals(ProcessKey other) { return Pid == other.Pid && Start == other.Start; }
        public override bool Equals(object obj) { return obj is ProcessKey && Equals((ProcessKey)obj); }
        public override int GetHashCode() { return Pid ^ Start.GetHashCode(); }
    }

    /// <summary>One stray and everything it started.</summary>
    public sealed class Stray
    {
        public ProcessKey Id;
        public StrayKind Kind;
        public string Name;
        public string Command;
        public string Folder;
        /// <summary>
        /// Each with the start time it was listed with, which is what proves a
        /// pid is still the same process.
        /// </summary>
        public List<ProcessKey> Members;
        public ulong Bytes;

        public string KindTitle
        {
            get
            {
                switch (Kind)
                {
                    case StrayKind.Agent: return "AI agent";
                    case StrayKind.McpServer: return "MCP server";
                    case StrayKind.DevServer: return "Dev server";
                    default: return "Developer tool";
                }
            }
        }

        public string Title
        {
            get
            {
                string project = Folder == null ? "" : Strays.Leaf(Folder.TrimEnd('\\'));
                return project.Length == 0 || project.EndsWith(":") ? Name : KindTitle + " for " + project;
            }
        }
    }

    /// <summary>
    /// Decides what counts as a stray: a developer process whose parent has gone,
    /// with no terminal and no window, that is not a service. A port of
    /// Strays.swift. The rules err toward leaving things out, because a wrong row
    /// invites quitting work in use.
    /// </summary>
    public static class Strays
    {
        public static readonly TimeSpan MinimumAge = TimeSpan.FromSeconds(60);

        private static readonly HashSet<string> Runtimes = new HashSet<string> {
            "node", "bun", "deno", "ruby", "java", "javaw", "npm", "npx", "pnpm", "yarn",
            "uv", "uvx", "tsx", "tsserver", "gopls", "rust-analyzer", "esbuild",
        };
        private static readonly HashSet<string> Agents = new HashSet<string> { "claude", "codex", "gemini", "aider", "opencode" };
        private static readonly string[] DevServerMarks = {
            "vite", "webpack", "next dev", "nodemon", "http.server", "runserver",
            "uvicorn", "rails server", "esbuild --watch",
        };
        /// <summary>
        /// Folders of a runtime itself under Program Files or AppData\Programs.
        /// Any other program there is an app, and a node.exe inside it is that
        /// app's helper. This stands in for the Mac's ".app/" test.
        /// </summary>
        /// <remarks>The whole name, with at most a version behind it: "git" is not "GitHub Desktop".</remarks>
        private static readonly Regex RuntimeHome = new Regex(@"^(nodejs|python|java|eclipse adoptium|microsoft\\jdk|ruby|deno|bun|git|uv)([ -]?\d[^\\]*)?\\");

        public static string Leaf(string path)
        {
            if (string.IsNullOrEmpty(path)) return "";
            int i = path.LastIndexOfAny(new[] { '\\', '/' });
            return i < 0 ? path : path.Substring(i + 1);
        }

        /// <summary>"C:\x\Node.EXE" is "node", whichever way it was typed.</summary>
        public static string Program(string path)
        {
            string leaf = Leaf(path).ToLowerInvariant();
            foreach (string ext in new[] { ".exe", ".cmd", ".bat", ".ps1" })
                if (leaf.EndsWith(ext)) return leaf.Substring(0, leaf.Length - ext.Length);
            return leaf;
        }

        /// <summary>
        /// cmd /c, which is how npm, npx and most MCP clients start things on
        /// Windows. It has no Mac counterpart, and it is usually the orphan:
        /// judging it by its own name would miss the server underneath.
        /// </summary>
        public static bool IsWrapper(StrayProcess p)
        {
            return Program(p.Path) == "cmd"
                && p.Args.Skip(1).Any(a => a.StartsWith("/c", StringComparison.OrdinalIgnoreCase));
        }

        public static bool InsideApp(string path)
        {
            string p = path.ToLowerInvariant();
            foreach (string root in new[] { "\\program files\\", "\\program files (x86)\\", "\\appdata\\local\\programs\\" })
            {
                int i = p.IndexOf(root, StringComparison.Ordinal);
                if (i < 0) continue;
                return !RuntimeHome.IsMatch(p.Substring(i + root.Length));
            }
            return false;
        }

        public static StrayKind? Classify(StrayProcess p, DateTime now)
        {
            return Abandoned(p, now) ? KindOf(p) : null;
        }

        private static bool Abandoned(StrayProcess p, DateTime now)
        {
            return p.Mine && p.Orphan && !p.HasTerminal && !p.HasWindow && !p.Service
                && now.ToFileTimeUtc() - p.Start >= MinimumAge.Ticks;
        }

        /// <summary>What it is, leaving aside whether anyone still wants it.</summary>
        private static StrayKind? KindOf(StrayProcess p)
        {
            if (Guard.IsProtected(p.Path) || Guard.IsSystemPath(p.Path) || InsideApp(p.Path)) return null;

            var names = new[] { Program(p.Path), Program(p.Args.FirstOrDefault() ?? "") };
            string line = string.Join(" ", p.Args).ToLowerInvariant().Replace('\\', '/');
            // These outlive their terminal on purpose and look after other work.
            // On Windows PM2 does not rename itself, so it is known by its script.
            if (line.Contains("god daemon") || line.Contains("/pm2/lib/daemon") || line.Contains("gradledaemon")) return null;
            if (p.Args.Skip(1).Any(a => a == "daemon" || a == "--daemon" || a == "--managed-daemon")) return null;

            if (names.Any(Agents.Contains) || line.Contains("/claude/versions/") || line.Contains("@anthropic-ai/claude-code"))
                return StrayKind.Agent;
            // What a program is given counts only if it is a language runtime: a
            // robocopy or ffmpeg job on a file named "mcp" is not a server.
            if (!names.Any(n => Runtimes.Contains(n) || n.StartsWith("python", StringComparison.Ordinal)))
                return names.Any(n => n.Contains("mcp")) ? (StrayKind?)StrayKind.McpServer : null;
            if (RunsMcp(p)) return StrayKind.McpServer;
            if (DevServerMarks.Any(line.Contains)) return StrayKind.DevServer;
            return StrayKind.Tool;
        }

        /// <summary>
        /// Looks for "mcp" in what is being run: the script, module or package. A
        /// project folder that happens to say "mcp" does not count.
        /// </summary>
        private static bool RunsMcp(StrayProcess p)
        {
            var targets = new List<string> { Leaf(p.Path) };
            string target = p.Args.Skip(1).SkipWhile(a => a.StartsWith("-") || a == "exec" || a == "run").FirstOrDefault();
            if (target != null)
            {
                target = target.Replace('\\', '/');
                const string mark = "/node_modules/";
                int modules = target.IndexOf(mark, StringComparison.Ordinal);
                if (target.StartsWith("@")) targets.Add(target);
                else if (modules >= 0)
                {
                    string inside = target.Substring(modules + mark.Length);
                    // npx runs as node_modules/npm/bin/npx-cli.js <package>.
                    if (inside.StartsWith("npm/bin/", StringComparison.Ordinal))
                    {
                        string package = p.Args.Skip(2).SkipWhile(a => a.StartsWith("-") || a == "exec").FirstOrDefault();
                        if (package != null) targets.Add(package.StartsWith("@") ? package : Leaf(package));
                    }
                    else targets.Add(inside);
                }
                else
                {
                    string[] parts = target.Split(new[] { '/' }, StringSplitOptions.RemoveEmptyEntries);
                    string file = parts.LastOrDefault() ?? target;
                    targets.Add(file);
                    // index.js says nothing; the folder holding it does.
                    string stem = file.Contains(".") ? file.Substring(0, file.LastIndexOf('.')) : file;
                    if (stem == "index" || stem == "main" || stem == "cli")
                    {
                        string holder = parts.Take(Math.Max(0, parts.Length - 1)).Reverse()
                            .FirstOrDefault(x => !new[] { "dist", "build", "src", "bin", "lib" }.Contains(x));
                        if (holder != null) targets.Add(holder);
                    }
                }
            }
            return targets.Select(t => t.ToLowerInvariant()).Any(t => t.Contains("mcp") || t.Contains("modelcontextprotocol"));
        }

        /// <summary>
        /// Everything below a process, not entering what is in stopAt. Visited pids
        /// are remembered: a number used again can make the parent chain a circle,
        /// and this must end all the same.
        /// </summary>
        public static List<int> Descendants(int pid, Dictionary<int, List<int>> children, HashSet<int> stopAt)
        {
            var seen = new HashSet<int> { pid };
            var found = new List<int>();
            var queue = new Queue<int>();
            queue.Enqueue(pid);
            while (queue.Count > 0)
            {
                List<int> kids;
                if (!children.TryGetValue(queue.Dequeue(), out kids)) continue;
                foreach (int kid in kids)
                {
                    if (!seen.Add(kid) || (stopAt != null && stopAt.Contains(kid))) continue;
                    found.Add(kid);
                    queue.Enqueue(kid);
                }
            }
            return found;
        }

        /// <summary>
        /// Strays with their process trees, largest first. A tree with a terminal
        /// or a window anywhere in it is in use. Services, protected and kept
        /// programs inside a tree are left alone, along with what they started.
        /// </summary>
        public static List<Stray> Build(IList<StrayProcess> procs, Dictionary<int, ulong> memory, DateTime now, HashSet<string> keep)
        {
            var children = new Dictionary<int, List<int>>();
            var byPid = new Dictionary<int, StrayProcess>();
            foreach (StrayProcess p in procs)
            {
                byPid[p.Pid] = p;
                // An orphan's parent number now belongs to nobody, or to a stranger.
                if (p.Orphan) continue;
                List<int> kids;
                if (!children.TryGetValue(p.Ppid, out kids)) children[p.Ppid] = kids = new List<int>();
                kids.Add(p.Pid);
            }

            Func<StrayProcess, bool> untouchable = p => !p.Mine || p.Service || keep.Contains(p.Path)
                || Guard.IsProtected(p.Path) || InsideApp(p.Path);

            var found = new List<Stray>();
            foreach (StrayProcess p in procs)
            {
                if (keep.Contains(p.Path) || !Abandoned(p, now)) continue;
                List<int> tree = Descendants(p.Pid, children, null);
                if (tree.Any(x => byPid[x].HasTerminal || byPid[x].HasWindow)) continue;
                var spared = new HashSet<int>(tree.Where(x => untouchable(byPid[x])));
                List<int> below = Descendants(p.Pid, children, spared).OrderBy(x => x).ToList();

                StrayProcess speaks = p;
                StrayKind? kind = KindOf(p);
                if (IsWrapper(p))
                {
                    // Only a stray if what it wraps is a developer tool. The most
                    // telling one names the row: npx starts as a plain tool, and the
                    // MCP server is the process under it.
                    var best = below.Select(x => new { Process = byPid[x], Kind = KindOf(byPid[x]) })
                        .Where(x => x.Kind != null).OrderBy(x => (int)x.Kind.Value).FirstOrDefault();
                    if (best == null) continue;
                    speaks = best.Process;
                    kind = best.Kind;
                }
                if (kind == null) continue;

                var pids = new List<int> { p.Pid };
                pids.AddRange(below);
                ulong bytes = 0;
                foreach (int pid in pids) { ulong b; if (memory.TryGetValue(pid, out b)) bytes += b; }
                found.Add(new Stray
                {
                    Id = new ProcessKey(p.Pid, p.Start), Kind = kind.Value, Name = NameOf(speaks),
                    Command = ShortCommand(speaks.Args), Folder = speaks.Folder ?? p.Folder,
                    Members = pids.Select(x => new ProcessKey(x, byPid[x].Start)).ToList(), Bytes = bytes,
                });
            }
            return found.OrderByDescending(s => s.Bytes).ThenBy(s => s.Id.Pid).ToList();
        }

        /// <summary>A short label: the script or module being run, else the program.</summary>
        private static string NameOf(StrayProcess p)
        {
            string program = Program(p.Args.FirstOrDefault() ?? p.Path);
            var rest = p.Args.Skip(1).ToList();
            if (rest.Count > 1 && rest[0] == "-m") return program + " " + rest[1];
            string script = rest.SkipWhile(a => a.StartsWith("-")).FirstOrDefault();
            return script == null ? program : program + " " + Leaf(script);
        }

        /// <summary>
        /// The command with the program's folder taken off, so what it was asked
        /// to do is what shows.
        /// </summary>
        public static string ShortCommand(string[] args)
        {
            if (args.Length == 0) return "";
            return string.Join(" ", new[] { Program(args[0]) }.Concat(args.Skip(1)));
        }
    }
}
