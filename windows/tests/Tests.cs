using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;

namespace Boost
{
    /// <summary>
    /// A runner of forty lines and not a test package, so that the tests, like the
    /// app, build with the compiler that comes with Windows. Names say what must be
    /// true and why, as in the Mac tests they follow.
    /// </summary>
    [AttributeUsage(AttributeTargets.Method)]
    public sealed class TestAttribute : Attribute { public readonly string Name; public TestAttribute(string name) { Name = name; } }

    public static class Runner
    {
        public static int Main(string[] args)
        {
            if (args.Length > 0 && args[0] == StrayScan.ProbeArgument) return StrayScan.Probe(args.Skip(1).ToArray());
            // Copies of this program stand in for a leftover server, see LiveTests.
            if (args.Length > 0 && args[0] == "--sleep") { Thread.Sleep(60000); return 0; }
            if (args.Length > 0 && args[0] == "--remember") return LiveTests.Remember();
            if (args.Length > 0 && args[0] == "--updated") return UpdateTests.Started(args);
            if (args.Length > 0 && args[0] == "--watchdog") return Program.Main(args);
            if (args.Length == 1 && args[0].StartsWith("--window")) { UiTests.Sta(() => EngineTests.ShowWindow(args[0])); return 0; }
            if (args.Length == 2 && args[0] == "--hold") { EngineTests.Hold(args[1]); return 0; }
            if (args.Length > 2 && args[0] == "--start") { LiveTests.Start(args[1], string.Join(" ", args.Skip(2))); return 0; }

            // Never the real settings of whoever runs the tests. Copies started from here inherit it.
            string data = Path.Combine(Path.GetTempPath(), "boost-data-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(data);
            Environment.SetEnvironmentVariable("BOOST_DATA", data);
            if (!IsApart(data)) { Console.WriteLine("Stopped: these tests would write into the real settings of Boost."); return 1; }
            var wanted = args.Length == 0 ? null : args[0];
            int failed = 0, run = 0;
            Stopwatch took = Stopwatch.StartNew();
            foreach (Type type in typeof(Runner).Assembly.GetTypes().Where(t => t.Name.EndsWith("Tests") && (wanted == null || t.Name == wanted)))
                foreach (MethodInfo m in type.GetMethods(BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic))
                {
                    var test = (TestAttribute)Attribute.GetCustomAttribute(m, typeof(TestAttribute));
                    if (test == null) continue;
                    run++;
                    try { m.Invoke(null, null); Console.WriteLine("  ok    " + test.Name); }
                    catch (TargetInvocationException e)
                    {
                        failed++;
                        Console.WriteLine("  FAIL  " + type.Name + ": " + test.Name + "\n        " + e.InnerException.Message + "\n" + e.InnerException.StackTrace);
                    }
                }
            // Just ended programs stay locked for a moment.
            LiveTests.Until(() => { try { Directory.Delete(data, true); return true; } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; } });
            Console.WriteLine((wanted ?? "All") + ": " + run + " run, " + failed + " failed, " + took.Elapsed.TotalSeconds.ToString("0") + " s");
            // Nothing run is a failure too: a typo in a name must not look like success.
            return failed == 0 && run > 0 ? 0 : 1;
        }

        /// <summary>
        /// Program decides where its data lies as soon as anything needs one of its fields, and a
        /// method that names one needs it before its first line runs. So this is a method of its
        /// own, and Main must not name any: it once did, and the tests wrote into real settings.
        /// </summary>
        [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
        private static bool IsApart(string data) { return Program.Data == data; }
    }

    public static class Check
    {
        public static void True(bool ok, string what) { if (!ok) throw new Exception(what); }
        public static void Equal<T>(T expected, T actual)
        {
            if (!EqualityComparer<T>.Default.Equals(expected, actual)) throw new Exception("expected " + expected + ", got " + actual);
        }
        public static void Same<T>(IEnumerable<T> expected, IEnumerable<T> actual) { Equal(string.Join(",", expected), string.Join(",", actual)); }
    }

    /// <summary>Getting this wrong means offering to quit something in use, so most of these are about what must not be listed.</summary>
    public static class StrayTests
    {
        private static readonly DateTime Now = new DateTime(2026, 1, 1, 12, 0, 0, DateTimeKind.Utc);
        private const string Node = @"C:\Program Files\nodejs\node.exe";

        private static StrayProcess P(int pid = 100, int ppid = 9, bool orphan = true, int age = 3600, string path = Node, string[] args = null)
        {
            return new StrayProcess { Pid = pid, Ppid = ppid, Orphan = orphan, Mine = true, Start = Now.ToFileTimeUtc() - age * 10000000L, Path = path, Args = args ?? new[] { "node", "server.js" }, Folder = @"C:\Users\x\proj" };
        }
        private static StrayKind? Kind(StrayProcess p) { return Strays.Classify(p, Now); }
        private static StrayKind? Kind(string path, params string[] args) { return Kind(P(path: path, args: args)); }
        private static List<Stray> Build(string[] keep, params StrayProcess[] procs)
        {
            return Strays.Build(procs, procs.ToDictionary(p => p.Pid, p => (ulong)p.Pid), Now, new HashSet<string>(keep));
        }
        private static List<Stray> Build(params StrayProcess[] procs) { return Build(new string[0], procs); }

        [Test("An orphaned node process is a stray")]
        static void Orphan() { Check.Equal<StrayKind?>(StrayKind.Tool, Kind(P())); }

        [Test("MCP servers, dev servers and agents are told apart")]
        static void Kinds()
        {
            Check.Equal<StrayKind?>(StrayKind.McpServer, Kind(Node, "node", @"C:\x\mcp-server-github\index.js"));
            Check.Equal<StrayKind?>(StrayKind.DevServer, Kind(Node, "node", @"C:\x\node_modules\vite\bin\vite.js"));
            Check.Equal<StrayKind?>(StrayKind.DevServer, Kind(@"C:\Python312\python.exe", "python", "-m", "http.server"));
            Check.Equal<StrayKind?>(StrayKind.Agent, Kind(@"C:\Users\x\.local\bin\claude.exe", "claude"));
        }

        [Test("A process that is in use, or not mine, is left alone")]
        static void InUse()
        {
            Check.True(Kind(P(orphan: false)) == null, "has its parent");
            foreach (Action<StrayProcess> change in new Action<StrayProcess>[] { p => p.Mine = false, p => p.HasTerminal = true, p => p.HasWindow = true, p => p.Service = true })
            {
                StrayProcess p = P();
                change(p);
                Check.True(Kind(p) == null, "listed although in use");
            }
        }

        [Test("Something that just started is not judged yet")]
        static void Young() { Check.True(Kind(P(age: 20)) == null, "too young"); }

        [Test("A node.exe inside an app belongs to that app, a runtime's own folder does not count as one")]
        static void InsideApp()
        {
            Check.True(Kind(@"C:\Users\x\AppData\Local\Programs\Some App\node.exe", "node", "x.js") == null, "app helper");
            Check.True(Kind(@"C:\Program Files\Adobe\node.exe", "node", "x.js") == null, "app helper");
            foreach (string app in new[] { @"GitHub Desktop\node.exe", @"Git Extensions\node.exe", @"JavaScript Studio\node.exe", @"Bunny\node.exe" })
                Check.True(Kind(@"C:\Program Files\" + app, "node", "x.js") == null, app);
            foreach (string runtime in new[] { @"nodejs\node.exe", @"Python312\python.exe", @"Python 3.12\python.exe", @"Java\jdk-21\bin\java.exe", @"Microsoft\jdk-17.0.1\bin\java.exe" })
                Check.Equal<StrayKind?>(StrayKind.Tool, Kind(@"C:\Program Files\" + runtime, "x", "w.js"));
            Check.Equal<StrayKind?>(StrayKind.Tool, Kind(@"C:\Users\x\AppData\Local\Programs\Python\Python312\python.exe", "python", "w.py"));
        }

        [Test("System programs and unknown ones are never listed")]
        static void Unknown()
        {
            Check.True(Kind(Environment.GetFolderPath(Environment.SpecialFolder.Windows) + @"\System32\svchost.exe", "svchost") == null, "svchost");
            Check.True(Kind(@"C:\Users\x\bin\mydaemon.exe", "mydaemon") == null, "unknown");
            Check.True(Kind("", "node") == null, "a path that could not be read");
        }

        [Test("\"mcp\" in a folder name does not make something an MCP server")]
        static void McpFolder()
        {
            Check.True(Kind(@"C:\mcp-notes\bin\mydaemon.exe", @"C:\mcp-notes\bin\mydaemon.exe") == null, "daemon");
            Check.Equal<StrayKind?>(StrayKind.Tool, Kind(Node, "node", @"C:\mcp-notes\server.js"));
        }

        [Test("MCP servers are recognised by package, module or program name, also through npx")]
        static void McpNames()
        {
            Check.Equal<StrayKind?>(StrayKind.McpServer, Kind(Node, "node", @"C:\Program Files\nodejs\node_modules\npm\bin\npx-cli.js", "-y", "@modelcontextprotocol/server-filesystem"));
            Check.Equal<StrayKind?>(StrayKind.McpServer, Kind(@"C:\Python312\python.exe", "python", "-m", "mcp_server_fetch"));
            Check.Equal<StrayKind?>(StrayKind.McpServer, Kind(Node, "node", @"C:\x\node_modules\@playwright\mcp\cli.js"));
            Check.Equal<StrayKind?>(StrayKind.McpServer, Kind(@"C:\tools\github-mcp-server.exe", "github-mcp-server"));
            Check.Equal<StrayKind?>(StrayKind.Tool, Kind(Node, "node", @"C:\Program Files\nodejs\node_modules\npm\bin\npx-cli.js", "-y", "prettier"));
        }

        [Test("A backup or encode that merely names mcp is not an MCP server")]
        static void McpArgument() { Check.True(Kind(@"C:\tools\ffmpeg.exe", "ffmpeg", "mcp-talk.mov") == null, "ffmpeg"); }

        [Test("Daemons that manage other work are not strays")]
        static void Daemons()
        {
            Check.True(Kind(Node, "node", @"C:\Users\x\AppData\Roaming\npm\node_modules\pm2\lib\Daemon.js") == null, "pm2");
            Check.True(Kind(@"C:\Program Files\Java\jdk\bin\java.exe", "java", "org.gradle.launcher.daemon.bootstrap.GradleDaemon") == null, "gradle");
            Check.True(Kind(Node, "node", "watcher.js", "--daemon") == null, "declared");
            Check.Equal<StrayKind?>(StrayKind.Tool, Kind(Node, "node", @"C:\daemon-notes\server.js"));
        }

        [Test("Children are counted inside their stray, not listed twice")]
        static void Tree()
        {
            List<Stray> found = Build(P(100), P(101, 100, false));
            Check.Equal(1, found.Count);
            Check.Same(new[] { 100, 101 }, found[0].Members.Select(m => m.Pid));
            Check.Equal(201UL, found[0].Bytes);
        }

        [Test("cmd /c is judged by what it wraps, which is how npx starts servers on Windows")]
        static void Wrapper()
        {
            string cmd = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + @"\System32\cmd.exe";
            StrayProcess shell = P(100, path: cmd, args: new[] { "cmd", "/d", "/s", "/c", "npx some-mcp" });
            StrayProcess npx = P(101, 100, false, args: new[] { "node", @"C:\n\node_modules\npm\bin\npx-cli.js", "x" });
            StrayProcess server = P(102, 101, false, args: new[] { "node", @"C:\c\_npx\1\node_modules\@modelcontextprotocol\server-memory\dist\index.js" });
            List<Stray> found = Build(shell, npx, server);
            Check.Equal(1, found.Count);
            Check.Equal(StrayKind.McpServer, found[0].Kind);
            Check.Same(new[] { 100, 101, 102 }, found[0].Members.Select(m => m.Pid));
            Check.Equal(0, Build(shell, P(101, 100, false, path: @"C:\tools\backup.exe", args: new[] { "backup" })).Count);
            Check.Equal(0, Build(P(100, path: cmd, args: new[] { "cmd" }), npx).Count);
        }

        [Test("A tree with a terminal or a window anywhere in it is in use")]
        static void ChildInUse()
        {
            StrayProcess terminal = P(101, 100, false), window = P(101, 100, false);
            terminal.HasTerminal = true;
            window.HasWindow = true;
            Check.Equal(0, Build(P(100), terminal).Count);
            Check.Equal(0, Build(P(100), window).Count);
        }

        [Test("Apps, services and kept programs inside a tree are left out, with what they started")]
        static void Spared()
        {
            StrayProcess service = P(103, 100, false);
            service.Service = true;
            List<Stray> found = Build(new[] { @"C:\redis\redis.exe" }, P(100), P(101, 100, false, path: @"C:\Program Files\Safari\safari.exe"), P(102, 101, false),
                service, P(104, 100, false, path: @"C:\redis\redis.exe"), P(105, 100, false));
            Check.Same(new[] { 100, 105 }, found[0].Members.Select(m => m.Pid));
        }

        [Test("A program on the Keep list is never listed")]
        static void Kept() { Check.Equal(0, Build(new[] { Node }, P()).Count); }

        [Test("An orphan is not hung under whoever has its parent's number now")]
        static void ReusedParent()
        {
            List<Stray> found = Build(P(100), P(101, 100, orphan: true, path: @"C:\Users\x\game.exe", args: new[] { "game" }));
            Check.Same(new[] { 100 }, found[0].Members.Select(m => m.Pid));
        }

        [Test("A circle of parents ends")]
        static void Circle()
        {
            var children = new Dictionary<int, List<int>> { { 1, new List<int> { 2 } }, { 2, new List<int> { 1, 3 } } };
            Check.Same(new[] { 2, 3 }, Strays.Descendants(1, children, null));
        }
    }

    public static class GuardTests
    {
        [Test("Ending any of these takes Windows or the desktop with it")]
        static void Critical()
        {
            foreach (string name in new[] { "csrss", "wininit", "winlogon", "services", "lsass", "smss", "svchost", "dwm", "explorer", "sihost", "fontdrvhost", "conhost",
                "MsMpEng", "Registry", "Memory Compression", "System", "ctfmon", "taskhostw", "ShellHost", "SearchHost", "StartMenuExperienceHost", "RuntimeBroker", "audiodg" })
                Check.True(Guard.IsProtected(@"C:\Windows\System32\" + name + ".exe") && Guard.IsProtected(name.ToUpperInvariant()), name);
        }

        [Test("Boost cannot close or pause itself")]
        static void Self() { Check.True(Guard.IsProtected(@"C:\Users\x\Boost.exe"), "itself"); Check.True(Guard.IsProtected(@"C:\Users\x\Boost Pro.exe"), "Boost Pro"); }

        [Test("What cannot be named cannot be touched")]
        static void Nameless() { Check.True(Guard.IsProtected("") && Guard.IsProtected(null), "nameless"); }

        [Test("Protection matches whole names, not parts of them")]
        static void Whole()
        {
            foreach (string name in new[] { "Spotify", "Discord", "Code", "ExplorerPlus", "dwmtool", "chrome", "SystemMonitor" }) Check.True(!Guard.IsProtected(@"C:\a\" + name + ".exe"), name);
        }

        [Test("Windows' own software is recognised by path")]
        static void SystemPath()
        {
            string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            Check.True(Guard.IsSystemPath(windows + @"\System32\notepad.exe"), "system32");
            Check.True(!Guard.IsSystemPath(windows + @"Apps\a.exe") && !Guard.IsSystemPath(@"C:\Program Files\a.exe"), "elsewhere");
        }
    }

    public static class DecisionTests
    {
        [Test("The page file is told of when it grows past the line, not while it stays there")]
        static void Paging()
        {
            var a = new PageAlerts();
            var t = new DateTime(2026, 1, 1, 12, 0, 0, DateTimeKind.Utc);
            const ulong GB = 1UL << 30;
            Check.True(!a.Evaluate(5 * GB, 2 * GB, t), "how it was at the start is no news");
            Check.True(!a.Evaluate(1 * GB, 2 * GB, t.AddMinutes(1)), "it shrank");
            Check.True(a.Evaluate(3 * GB, 2 * GB, t.AddMinutes(2)), "it grew past the line");
            Check.True(!a.Evaluate(4 * GB, 2 * GB, t.AddMinutes(3)), "it only stayed there");
            a.Evaluate(1 * GB, 2 * GB, t.AddMinutes(4));
            Check.True(!a.Evaluate(3 * GB, 2 * GB, t.AddMinutes(5)), "twice within minutes");
            a.Evaluate(1 * GB, 2 * GB, t.AddMinutes(6));
            Check.True(a.Evaluate(3 * GB, 2 * GB, t.AddMinutes(30)), "later it counts again");
            Check.True(!a.Evaluate(3 * GB, 1 * GB, t.AddMinutes(60)), "moving the line is no news");
        }

        [Test("Large figures are short, and small ones stay exact")]
        static void Figures()
        {
            const ulong MB = 1UL << 20, GB = 1UL << 30;
            Check.Equal("994 GB", Format.Whole(994 * GB));
            Check.Equal("1.8 TB", Format.Whole(1863 * GB));
            Check.Equal("640 MB", Format.Whole(640 * MB));
            Check.Equal("9.6 GB", Format.Short(9830 * MB));
            Check.Equal("310 MB", Format.Short(310 * MB));
            Check.Equal("0 MB", Format.Short(0));
        }

        [Test("The list of cleans survives a restart, and a broken line does not stop it")]
        static void Cleans()
        {
            var one = new Cleaned { What = "a|b\nc", When = new DateTime(2026, 5, 4, 3, 2, 1, DateTimeKind.Utc), Bytes = 77, ToBin = true };
            List<Cleaned> back = Cleaned.Read(new[] { "rubbish", "1|2", "-5|1||x", "99999999999999999999|1||x", one.ToString() });
            Check.Equal(1, back.Count);
            Check.Equal("a|b c", back[0].What);
            Check.Equal(one.When, back[0].When);
            Check.True(back[0].ToBin && back[0].Bytes == 77, "the rest of it");
            Check.Equal(0, Cleaned.Read(null).Count);
        }

        [Test("The icon of an installed app is a file on this PC, or none")]
        static void IconFile()
        {
            Check.Equal(@"C:\App\a.exe", Installed.IconFile("\"C:\\App\\a.exe\",0"));
            Check.Equal(@"C:\App\a.exe", Installed.IconFile(@"C:\App\a.exe,-101"));
            Check.Equal(@"C:\A, B\a.ico", Installed.IconFile(@"C:\A, B\a.ico"));
            foreach (string bad in new[] { null, "", ",0", @"\\server\share\a.exe", "a.exe", "C:a.exe", "C:\\a|b.exe" }) Check.True(Installed.IconFile(bad) == null, bad);
        }

        private const ulong GB = 1073741824;
        private static readonly DateTime T = new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc);

        private static MemoryStats Memory(ulong free, ulong commit = 10) { return new MemoryStats { Total = 100 * GB, Available = free * GB, Commit = commit * GB, CommitLimit = 100 * GB }; }

        [Test("A healthy PC is told so")]
        static void Healthy()
        {
            var found = Diagnosis.Findings(new Diagnosis.Input { Memory = Memory(50), DiskFree = 200 * GB, DiskTotal = 500 * GB });
            Check.Equal(0, found.Count);
            Check.Equal("Nothing is slowing your PC down", Diagnosis.Headline(found));
        }

        [Test("Low memory, a full commit charge and Windows' own signal each count")]
        static void Levels()
        {
            Check.Equal(MemoryLevel.Easy, Memory(20).Level);
            Check.Equal(MemoryLevel.Busy, Memory(10).Level);
            Check.Equal(MemoryLevel.Tight, Memory(4).Level);
            Check.Equal(MemoryLevel.Tight, Memory(50, 96).Level);
            MemoryStats signalled = Memory(50);
            signalled.LowSignal = true;
            Check.Equal(MemoryLevel.Tight, signalled.Level);
            Check.Equal(MemoryLevel.Easy, new MemoryStats().Level);
        }

        [Test("An app is named only if it holds a real share")]
        static void Culprit()
        {
            Func<ulong, Finding> with = gb => Diagnosis.Findings(new Diagnosis.Input { Memory = Memory(4), Apps = { new Diagnosis.App { Id = "a", Name = "Chrome", Bytes = gb * GB } } })[0];
            Check.Equal(Fix.Close, with(30).Fix);
            Check.Equal("a", with(30).AppId);
            Check.Equal(Fix.FreeMemory, with(5).Fix);
        }

        [Test("A busy moment is not a fault, a busy stretch is")]
        static void Busy()
        {
            Func<int, int> count = n => Diagnosis.Findings(new Diagnosis.Input { Memory = Memory(50), Cores = 8, Apps = { new Diagnosis.App { Id = "a", Name = "x", Cpu = 200, BusyReadings = n } } }).Count;
            Check.Equal(0, count(3));
            Check.Equal(1, count(4));
        }

        [Test("A nearly full disk is serious and comes first")]
        static void FullDisk()
        {
            var found = Diagnosis.Findings(new Diagnosis.Input { Memory = Memory(50), DiskFree = 5 * GB, DiskTotal = 500 * GB, StrayCount = 1, StrayBytes = GB });
            Check.Same(new[] { "disk", "strays" }, found.Select(f => f.Id));
            Check.Equal("Your disk is almost full", Diagnosis.Headline(found));
        }

        [Test("An alert waits a full minute, comes once, and not again within the cooldown")]
        static void Alert()
        {
            var a = new Alerts();
            Check.True(!a.Evaluate(true, T), "at once");
            Check.True(!a.Evaluate(true, T.AddSeconds(59)), "early");
            Check.True(a.Evaluate(true, T.AddSeconds(60)), "due");
            Check.True(!a.Evaluate(true, T.AddSeconds(200)), "twice");
            a.Evaluate(false, T.AddSeconds(210));
            a.Evaluate(true, T.AddSeconds(220));
            Check.True(!a.Evaluate(true, T.AddSeconds(300)), "in the cooldown");
            Check.True(a.Evaluate(true, T.AddSeconds(60 + 15 * 60)), "after it");
        }

        [Test("A brief spike raises no alert")]
        static void Spike()
        {
            var a = new Alerts();
            a.Evaluate(true, T);
            a.Evaluate(false, T.AddSeconds(30));
            Check.True(!a.Evaluate(true, T.AddSeconds(61)), "spike");
        }

        [Test("The lease survives a round trip, and nonsense in it is dropped")]
        static void LeaseText()
        {
            var keys = new[] { new ProcessKey(500, 1234567890123), new ProcessKey(20, 42) };
            Check.Same(new[] { 20, 500 }, Lease.Parse(Lease.Serialize(keys)).Select(k => k.Pid));
            Check.Equal(1234567890123, Lease.Parse(Lease.Serialize(keys))[1].Start);
            Check.Equal(0, Lease.Parse("boot:1\n4:99\n-3:5\nabc\n7\n:\n").Count);
            Check.Equal(0, Lease.Parse(null).Count);
        }

        [Test("History keeps one reading a minute and forgets the oldest")]
        static void HistoryLimits()
        {
            var h = new History();
            Check.True(h.Record(T, 0.5), "first");
            Check.True(!h.Record(T.AddSeconds(30), 0.9), "too soon");
            for (int i = 1; i < History.Capacity + 50; i++) h.Record(T.AddMinutes(i), 0.5);
            Check.Equal(History.Capacity, h.Samples.Count);
        }

        [Test("A clock set back does not stop the history")]
        static void ClockBack()
        {
            var h = new History();
            h.Record(T.AddDays(1), 0.5);
            Check.True(h.Record(T, 0.6), "blocked");
            Check.Equal(1, h.Samples.Count);
        }

        [Test("The chart keeps the spike and shows gaps as gaps")]
        static void Peaks()
        {
            var h = new History();
            for (int i = 0; i < 60; i++) h.Record(T.AddMinutes(i), i == 30 ? 0.95 : 0.4);
            int[] points = h.Points(TimeSpan.FromHours(2), T.AddMinutes(60), 12);
            Check.Equal(95, points.Max());
            Check.Equal(-1, points[0]);
        }

        [Test("The map fills its space and gives each tile its share")]
        static void Map()
        {
            var tiles = Treemap.Layout(new double[] { 60, 25, 10, 5 }, 400, 100);
            Check.True(Math.Abs(tiles.Sum(t => t.W * t.H) - 40000) < 1, "area");
            Check.True(Math.Abs(tiles[0].W * tiles[0].H - 24000) < 1, "share");
            Check.True(tiles.All(t => t.X >= -0.01 && t.Y >= -0.01 && t.X + t.W <= 400.01 && t.Y + t.H <= 100.01), "bounds");
            Check.Equal(3, Treemap.Layout(new double[] { 0, 0, 0 }, 10, 10).Length);
            Check.True(Treemap.Layout(new double[] { 5, 0 }, 10, 10).All(t => !double.IsNaN(t.W)), "zero weight");
        }

        [Test("Sizes read the same in every language")]
        static void Sizes()
        {
            Check.Equal("0 MB", Format.Bytes(0));
            Check.Equal("512 KB", Format.Bytes(512 * 1024));
            Check.Equal("1.50 GB", Format.Bytes(GB * 3 / 2));
            Check.Equal("700 GB", Format.Bytes(700 * GB));
        }

        [Test("Free Memory leaves the app in front, busy apps, paused ones and Windows alone")]
        static void WhoIsIdle()
        {
            Func<int, string, Proc> p = (pid, path) => new Proc { Pid = pid, Start = 1, Path = path, Mine = true, Private = GB };
            string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            var before = new List<Proc> { p(10, @"C:\a\idle.exe"), p(11, @"C:\a\front.exe"), p(12, @"C:\a\busy.exe"), p(13, windows + @"\System32\x.exe"), p(14, @"C:\a\other.exe"), p(15, @"C:\a\paused.exe") };
            var after = new List<Proc> { p(10, @"C:\a\idle.exe"), p(11, @"C:\a\front.exe"), p(12, @"C:\a\busy.exe"), p(13, windows + @"\System32\x.exe"), p(14, @"C:\a\other.exe"), p(15, @"C:\a\paused.exe"), p(16, @"C:\a\new.exe") };
            after[2].Cpu = 5000000;
            after[4].Mine = false;
            after[5].Suspended = true;
            // The helper of the app in front has another name, and so has the helper of a kept one.
            foreach (List<Proc> l in new[] { before, after })
                l.AddRange(new[] { p(20, @"C:\web\view.exe"), p(21, @"C:\k\kept.exe"), p(22, @"C:\web\view.exe"), p(23, @"C:\web\view.exe"), p(24, @"C:\k\alone.exe") });
            foreach (Proc x in after.Concat(before)) x.Ppid = x.Pid == 20 ? 11 : x.Pid == 22 ? 21 : x.Pid == 23 ? 10 : 0;
            var keep = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { @"c:\K\Kept.exe", @"C:\k\alone.exe" };
            HashSet<ProcessKey> leave = Reclaim.Leave(after, new Dictionary<int, List<IntPtr>>(), 11, keep);
            Check.Same(new[] { 10, 23 }, Reclaim.Idle(before, after, leave).Select(x => x.Pid).OrderBy(x => x));
            Check.Same(new[] { 11, 20, 21, 22, 24 }, leave.Select(k => k.Pid).OrderBy(x => x));
        }

        [Test("Free Memory waits for Windows to keep up, but not for ever")]
        static void Paces()
        {
            var idle = Enumerable.Range(10, 5).Select(i => new Proc { Pid = i }).ToList();
            var at = new List<int>();
            int clock = 0, clear = 0;
            // After each one Windows needs 600 ms to put away what came back.
            Func<MemoryStats> read = () => new MemoryStats { Total = 10 * GB, Available = 5 * GB, Modified = clock < clear ? GB : 0 };
            Reclaim.Outcome o = Reclaim.Run(read, () => idle, k => { at.Add(clock); clear = clock + 600; return true; }, ms => clock += ms);
            Check.True(o.Asked == 5 && !o.StoppedOnPaging, "did not finish");
            for (int i = 1; i < at.Count; i++) Check.True(at[i] - at[i - 1] >= 600, "did not wait");
            // One that never keeps up holds nobody for longer than the patience.
            clock = 0; clear = 0; at.Clear();
            o = Reclaim.Run(read, () => idle, k => { at.Add(clock); clear = int.MaxValue; return true; }, ms => clock += ms);
            Check.True(o.Asked == 5 && clock < 20000, "took " + clock);
        }

        [Test("Free Memory says what it really did")]
        static void WhatItSays()
        {
            var o = new Reclaim.Outcome { Freed = 803L << 20, Asked = 38 };
            Check.Equal("Freed 803 MB from 38 idle processes.", Engine.Freed(o, null));
            Check.Equal("Freed 803 MB from 38 idle processes. Windows' caches gave back 120 MB.", Engine.Freed(o, 120));
            Check.Equal("Freed 803 MB from 38 idle processes. Emptied 2.00 GB of memory cache.", Engine.Freed(o, 120, 2UL << 30));
            Check.True(Engine.Freed(o, Caches.Refused, 5).EndsWith("left alone, because that was not allowed."), "refused, and still said it emptied");
            Check.True(Engine.Freed(o, Caches.Refused).EndsWith("left alone, because that was not allowed."), "refused");
            Check.True(Engine.Freed(o, Caches.Failed).EndsWith("could not be cleared."), "failed");
            Check.Equal("There was little sitting idle to give back.", Engine.Freed(new Reclaim.Outcome { Freed = -5L << 20, Asked = 3 }, null));
            Check.True(Engine.Freed(new Reclaim.Outcome { Freed = -5, StoppedOnPaging = true }, null).EndsWith("Freed 0 MB."), "less than nothing");
        }

        [Test("Free Memory stops the moment Windows starts paging")]
        static void StopsOnPaging()
        {
            int reads = 0, trimmed = 0;
            var idle = Enumerable.Range(10, 20).Select(i => new Proc { Pid = i }).ToList();
            Reclaim.Outcome o = Reclaim.Run(() => new MemoryStats { Total = 10 * GB, Available = 5 * GB, PageFileUsed = reads++ >= 3 ? GB : 0 }, () => idle, k => { trimmed++; return true; }, ms => { });
            Check.True(o.StoppedOnPaging, "went on");
            Check.Equal(3, trimmed);
        }
    }

    /// <summary>Everything here happens in a made-up home folder that is removed afterwards.</summary>
    public static class DiskTests
    {
        private static readonly DateTime Now = DateTime.UtcNow;
        private static readonly KeyValuePair<string, string>[] Nobody = new KeyValuePair<string, string>[0];

        public static void Home(Action<string> test)
        {
            string home = Path.Combine(Disk.Resolve(Path.GetTempPath()), "boost-test-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(home);
            try { test(home); } finally { Wipe(new DirectoryInfo(home)); }
        }
        private static void Wipe(DirectoryInfo d)
        {
            foreach (DirectoryInfo sub in d.GetDirectories()) if (Files.IsLink(sub)) sub.Delete(); else Wipe(sub);
            foreach (FileInfo f in d.GetFiles()) { f.IsReadOnly = false; f.Delete(); }
            d.Delete();
        }
        public static string Put(string home, string path, int size = 1000, int daysOld = 0)
        {
            string file = Path.Combine(home, path);
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            File.WriteAllBytes(file, new byte[size]);
            if (daysOld > 0) { File.SetCreationTimeUtc(file, Now.AddDays(-daysOld)); File.SetLastWriteTimeUtc(file, Now.AddDays(-daysOld)); }
            return file;
        }
        public static void Age(string folder, int days)
        {
            foreach (DirectoryInfo d in new DirectoryInfo(folder).GetDirectories("*", SearchOption.AllDirectories)) d.LastWriteTimeUtc = Now.AddDays(-days);
            Directory.SetLastWriteTimeUtc(folder, Now.AddDays(-days));
        }
        /// <summary>A junction, which needs no administrator, unlike a symlink.</summary>
        private static void Junction(string link, string target)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(link));
            using (Process p = Process.Start(new ProcessStartInfo("cmd.exe", "/c mklink /J \"" + link + "\" \"" + target + "\"") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true })) p.WaitForExit();
            Check.True(Files.IsLink(new DirectoryInfo(link)), "the test could not make a junction");
        }
        private static CleanupTarget Row(string home, string id) { return DiskScan.Targets(home).First(t => t.Id == id); }
        private static bool Safe(string home, string path) { return DiskScan.IsSafeToDelete(Path.Combine(home, path), home, Disk.Resolve); }

        [Test("A cache is emptied, its folder stays, and what is beside it is not touched")]
        static void Clean()
        {
            Home(home =>
            {
                Put(home, @"AppData\Local\npm-cache\_cacache\content\a", 5000);
                string beside = Put(home, @"AppData\Local\npm-cache\settings.json");
                CleanupTarget js = Row(home, "js");
                DiskScan.Measure(js, Nobody, Now, () => false);
                Check.Equal(5000UL, js.Bytes);
                Check.Equal(5000UL, DiskScan.Clean(js, home, Nobody, Now, Disk.Resolve).Bytes);
                Check.True(Directory.Exists(Path.Combine(home, @"AppData\Local\npm-cache\_cacache")), "folder gone");
                Check.True(File.Exists(beside), "file beside it gone");
            });
        }

        [Test("A junction in a cache that points at your documents destroys nothing")]
        static void Trap()
        {
            Home(home =>
            {
                string thesis = Put(home, @"Documents\thesis.docx");
                Put(home, @"AppData\Local\pip\Cache\http\a");
                Junction(Path.Combine(home, @"AppData\Local\pip\Cache\docs"), Path.Combine(home, "Documents"));
                Junction(Path.Combine(home, @"AppData\Local\pip\Cache\http\deep"), Path.Combine(home, "Documents"));
                CleanupTarget python = Row(home, "python");
                DiskScan.Measure(python, Nobody, Now, () => false);
                Check.Equal(1000UL, python.Bytes);
                DiskScan.Clean(python, home, Nobody, Now, Disk.Resolve);
                Check.True(File.Exists(thesis), "the document was deleted");
                Check.True(!Safe(home, @"AppData\Local\pip\Cache\docs\thesis.docx"), "judged by its spelling");
            });
        }

        [Test("A cache of many small files is emptied, and the time it takes is shown")]
        static void ManyFiles()
        {
            Home(home =>
            {
                const int folders = 300, each = 40;
                System.Threading.Tasks.Parallel.For(0, folders, i => { for (int n = 0; n < each; n++) Put(home, @"AppData\Local\pip\Cache\" + i % 5 + "\\" + i + "\\" + n, 4096); });
                Stopwatch watch = Stopwatch.StartNew();
                CleanResult r = DiskScan.Clean(Row(home, "python"), home, Nobody, Now, Disk.Resolve);
                Console.WriteLine("        (" + folders * each + " files in " + watch.ElapsedMilliseconds + " ms)");
                Check.Equal(folders * each, r.Removed);
                Check.Equal((ulong)(folders * each * 4096), r.Bytes);
                Check.Equal(0, Directory.GetFileSystemEntries(Path.Combine(home, @"AppData\Local\pip\Cache")).Length);
            });
        }

        [Test("A file in use stays with its folder while the rest of the cache goes")]
        static void HeldFile()
        {
            Home(home =>
            {
                string held = Put(home, @"AppData\Local\pip\Cache\a\b\held", 700);
                for (int i = 0; i < 30; i++) Put(home, @"AppData\Local\pip\Cache\a\b\" + i, 10);
                Put(home, @"AppData\Local\pip\Cache\a\c\d", 10);
                ulong told = 0;
                object one = new object();
                using (new FileStream(held, FileMode.Open, FileAccess.Read, FileShare.None))
                {
                    CleanResult r = DiskScan.Clean(Row(home, "python"), home, Nobody, Now, Disk.Resolve, n => { lock (one) told += n; });
                    Check.Equal(31, r.Removed);
                    Check.Equal(1, r.Skipped);
                    Check.Equal(310UL, r.Bytes);
                    Check.Equal(310UL, told);
                }
                Check.True(File.Exists(held), "it went");
                Check.True(!Directory.Exists(Path.Combine(home, @"AppData\Local\pip\Cache\a\c")), "an empty folder stayed");
            });
        }

        [Test("On another drive large files are found, and Windows, programs and games are left out")]
        static void WholeDriveFiles()
        {
            Home(drive =>
            {
                foreach (string file in new[] { "film.mkv", @"Backup\old\photos.zip", @"Documents\thesis.zip",
                    @"Windows\a.bin", @"Program Files\App\b.bin", @"Users\somebody\c.bin", @"SteamLibrary\steamapps\common\Game\d.pak", @"Stuff\steamapps\e.pak",
                    @"Portable\Editor\data\f.bin", @"$RECYCLE.BIN\g.bin", @"FileHistory\me\Data\h.bin", @"Machines\pc.vhdx" }) Put(drive, file, 5000, 30);
                Put(drive, @"Portable\Editor\editor.dll", 10, 30);
                Func<ICollection<string>, string[]> names = drives => LargeFileScan.Scan(new[] { Path.Combine(drive, "Documents") }, 4000, Now, () => false, drives).Select(i => i.Name).OrderBy(n => n).ToArray();
                Check.Same(new[] { "thesis.zip" }, names(null));
                // The one in Documents once, although both ways lead there.
                Check.Same(new[] { "film.mkv", "photos.zip", "thesis.zip" }, names(new[] { drive }));
                DiskItem film = LargeFileScan.Scan(new string[0], 4000, Now, () => false, new[] { drive }).Single(i => i.Name == "film.mkv");
                Check.Equal(null, LargeFileScan.Verify(film, Now, Disk.Resolve));
            });
        }

        [Test("On another drive an old build is found, and the parts of an installed app are not taken for one")]
        static void WholeDriveProjects()
        {
            Home(drive =>
            {
                foreach (string project in new[] { @"work\site", @"Tools\Chat\resources\app", @"SteamLibrary\game" })
                {
                    Put(drive, project + @"\package.json", 10, 90);
                    Put(drive, project + @"\node_modules\x\index.js", 5000, 90);
                }
                Put(drive, @"Tools\Chat\ffmpeg.dll", 10, 90);
                Age(drive, 90);
                List<string> roots = WholeDrive.Folders(drive).ToList();
                Check.Same(new[] { "Tools", "work" }, roots.Select(Path.GetFileName).OrderBy(n => n));
                Check.Same(new[] { "site" }, ProjectScan.Scan(roots, 30, Now, () => false, roots).Select(i => i.Name));
            });
        }

        [Test("What appears in an old folder during a clean is looked at again before it goes")]
        static void NewWhileCleaning()
        {
            Home(home =>
            {
                CleanupTarget t = DiskScan.Targets(home).Single(r => r.MinimumAgeDays > 0);
                Check.True(t.Paths.Contains(Path.Combine(home, @"AppData\Local\Temp")), "not the row for old temporary files");
                foreach (string name in new[] { "a", "b" }) Put(home, @"AppData\Local\Temp\" + name + @"\old", 10, 30);
                Age(Path.Combine(home, @"AppData\Local\Temp"), 30);
                // A folder made today counts as new, whatever is in it.
                foreach (string name in new[] { "a", "b" }) Directory.SetCreationTimeUtc(Path.Combine(home, @"AppData\Local\Temp\" + name), Now.AddDays(-30));
                string second = null;
                // As soon as the first folder goes, a program writes into the other one.
                DiskScan.Clean(t, home, Nobody, Now, Disk.Resolve, n =>
                {
                    if (second != null) return;
                    second = Directory.Exists(Path.Combine(home, @"AppData\Local\Temp\b")) && !File.Exists(Path.Combine(home, @"AppData\Local\Temp\a\old")) ? "b" : "a";
                    Put(home, @"AppData\Local\Temp\" + second + @"\new", 10);
                });
                Check.True(second != null, "nothing was cleaned");
                Check.True(File.Exists(Path.Combine(home, @"AppData\Local\Temp\" + second + @"\new")), "the new file went");
            });
        }

        [Test("The drives of this PC are read, with the one Windows is on first")]
        static void Drives()
        {
            List<Drive> all = Disk.Drives();
            Check.True(all.Count > 0 && all[0].IsMain && all.Count(d => d.IsMain) == 1, "no main drive");
            Check.True(!all[0].NoBin && Disk.HasBin(Program.Data) && !Disk.HasBin("nowhere"), "bin");
            foreach (Drive d in all) Check.True(d.Total > 0 && d.Free <= d.Total && d.Name.Contains("(" + d.Root.TrimEnd('\\') + ")"), d.Name);
        }

        [Test("A whole cache folder that is really a link is not cleaned")]
        static void LinkedRoot()
        {
            Home(home =>
            {
                string thesis = Put(home, @"Documents\thesis.docx");
                Junction(Path.Combine(home, @"AppData\Local\pip\Cache"), Path.Combine(home, "Documents"));
                DiskScan.Clean(Row(home, "python"), home, Nobody, Now, Disk.Resolve);
                Check.True(File.Exists(thesis), "the document was deleted");
            });
        }

        [Test("Only what is strictly inside a known cache may be deleted")]
        static void Allowlist()
        {
            Home(home =>
            {
                foreach (string f in new[] { @"Documents\a.txt", @"AppData\Local\pip\pip.ini", @".cargo\bin\tool.exe", @".cargo\registry\src\a", @"AppData\Roaming\App\Cache\mine.db", @"AppData\Local\npm-cache-evil\x" }) Put(home, f);
                Check.True(Safe(home, @".cargo\registry\src\a"), "a cache");
                foreach (string f in new[] { "", "Documents", @"Documents\a.txt", @"AppData\Local", @"AppData\Local\pip\pip.ini", @".cargo", @".cargo\bin\tool.exe", @".cargo\registry",
                    @"AppData\Roaming\App\Cache\mine.db", @"AppData\Local\npm-cache-evil\x", @".cargo\registry\src\..\..\bin\tool.exe", @".cargo\registry\src\missing" }) Check.True(!Safe(home, f), "allowed: " + f);
                Check.True(!DiskScan.IsSafeToDelete(@"C:\Windows\notepad.exe", home, Disk.Resolve), "outside home");
                Check.True(!DiskScan.IsSafeToDelete(null, home, Disk.Resolve) && !DiskScan.IsSafeToDelete("a", home, Disk.Resolve), "not a path");
            });
        }

        [Test("Every row stays inside the second check, so the two lists cannot drift apart")]
        static void RowsAllowed()
        {
            Home(home =>
            {
                foreach (CleanupTarget t in DiskScan.Targets(home))
                    foreach (string p in t.Paths) { Put(home, Path.Combine(p.Substring(home.Length + 1), "x")); Check.True(Safe(home, Path.Combine(p, "x")), t.Id + ": " + p); }
            });
        }

        [Test("A cache in the older layout is emptied whole, though what shows it is a cache goes with it")]
        static void OldLayout()
        {
            Home(home =>
            {
                const string app = @"AppData\Roaming\Old Chat\";
                Put(home, app + "Local State");
                string notes = Put(home, app + "notes.db");
                foreach (string f in new[] { "data_0", "data_1", "f_000001", "index", "zz" }) Put(home, app + @"Cache\" + f);
                CleanResult r = DiskScan.Clean(Row(home, "inside-apps"), home, Nobody, Now, Disk.Resolve);
                Check.Equal(5, r.Removed);
                Check.Equal(0, r.Refused);
                Check.True(File.Exists(notes), "the app's own file went");
            });
        }

        [Test("A browser's cache is found, its logins and history are not")]
        static void Browser()
        {
            Home(home =>
            {
                const string data = @"AppData\Local\Google\Chrome\User Data\";
                Put(home, data + "Local State");
                string cookies = Put(home, data + @"Default\Network\Cookies"), history = Put(home, data + @"Default\History");
                Put(home, data + @"Default\Cache\Cache_Data\f_1", 7000);
                Put(home, data + @"Default\Code Cache\js\a", 500);
                CleanupTarget row = Row(home, "browsers");
                DiskScan.Measure(row, Nobody, Now, () => false);
                Check.Equal(7500UL, row.Bytes);
                Check.Equal(0, DiskScan.Clean(row, home, Nobody, Now, Disk.Resolve).Refused);
                Check.True(File.Exists(cookies) && File.Exists(history), "logins or history gone");
                Check.True(!File.Exists(Path.Combine(home, data + @"Default\Cache\Cache_Data\f_1")), "cache still there");
            });
        }

        [Test("A folder merely called Cache is not taken for a web cache")]
        static void PlainCache()
        {
            Home(home =>
            {
                Put(home, @"AppData\Roaming\Notes\Cache\only-copy.db");
                Put(home, @"AppData\Roaming\Slackish\Local State");
                Put(home, @"AppData\Roaming\Slackish\Cache\only-copy.db");
                Check.Equal(0, Row(home, "inside-apps").Paths.Count);
            });
        }

        [Test("What a running program was started from stays")]
        static void InUse()
        {
            Home(home =>
            {
                string used = Put(home, @"AppData\Local\npm-cache\_npx\abc\node_modules\srv\index.js"), idle = Put(home, @"AppData\Local\npm-cache\_npx\abcd\x.js");
                var running = new[] { new KeyValuePair<string, string>("node", "node.exe \"" + used.Replace('\\', '/') + "\" --port 1") };
                CleanupTarget npx = Row(home, "npx");
                DiskScan.Measure(npx, running, Now, () => false);
                Check.Equal(1000UL, npx.HeldBytes);
                Check.Equal("node", npx.HeldBy);
                DiskScan.Clean(npx, home, running, Now, Disk.Resolve);
                Check.True(File.Exists(used), "in use, and deleted");
                Check.True(!File.Exists(idle), "not in use, and kept");
            });
        }

        [Test("A file held open does not stop the rest, and is not counted as freed")]
        static void Locked()
        {
            Home(home =>
            {
                string locked = Put(home, @"AppData\Local\pip\Cache\a\locked", 100), other = Put(home, @"AppData\Local\pip\Cache\a\other", 200);
                using (new FileStream(locked, FileMode.Open, FileAccess.Read, FileShare.None))
                {
                    CleanResult r = DiskScan.Clean(Row(home, "python"), home, Nobody, Now, Disk.Resolve);
                    Check.Equal(200UL, r.Bytes);
                    Check.Equal(1, r.Skipped);
                }
                Check.True(File.Exists(locked) && !File.Exists(other), "wrong file gone");
            });
        }

        [Test("Read-only files, as Go leaves them, can still be cleaned")]
        static void ReadOnly()
        {
            Home(home =>
            {
                string f = Put(home, @"go\pkg\mod\a\b.go");
                File.SetAttributes(f, FileAttributes.ReadOnly);
                DiskScan.Clean(Row(home, "go-modules"), home, Nobody, Now, Disk.Resolve);
                Check.True(!File.Exists(f), "still there");
            });
        }

        [Test("Recent temporary files stay, also when only something deep inside is recent")]
        static void Temp()
        {
            Home(home =>
            {
                string old = Put(home, @"AppData\Local\Temp\old.tmp", 10, 30), fresh = Put(home, @"AppData\Local\Temp\new.tmp"), deep = Put(home, @"AppData\Local\Temp\job\a\b.tmp");
                Directory.SetLastWriteTimeUtc(Path.Combine(home, @"AppData\Local\Temp\job"), Now.AddDays(-30));
                DiskScan.Clean(Row(home, "temp"), home, Nobody, Now, Disk.Resolve);
                Check.True(!File.Exists(old) && File.Exists(fresh) && File.Exists(deep), "wrong files gone");
            });
        }

        [Test("A file copied to Temp today stays, however old the original is")]
        static void Copied()
        {
            Home(home =>
            {
                string copy = Put(home, @"AppData\Local\Temp\holiday.raw", 10, 900);
                File.SetCreationTimeUtc(copy, Now);
                CleanupTarget temp = Row(home, "temp");
                DiskScan.Measure(temp, Nobody, Now, () => false);
                Check.Equal(0UL, temp.Bytes);
                DiskScan.Clean(temp, home, Nobody, Now, Disk.Resolve);
                Check.True(File.Exists(copy), "it went");
            });
        }

        [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        private static extern int GetShortPathName(string path, System.Text.StringBuilder small, int size);

        [Test("A program started by the short name of its folder still counts as using it")]
        static void ShortNames()
        {
            Home(home =>
            {
                string script = Put(home, @"A Long Folder Name\tool\run.js");
                var small = new System.Text.StringBuilder(1000);
                GetShortPathName(Path.GetDirectoryName(Path.GetDirectoryName(script)), small, 1000);
                if (small.ToString().IndexOf('~') < 0) return;      // switched off on this drive, and then nobody can use one
                string line = "C:\\Program Files\\nodejs\\node.exe \"" + small.ToString().Replace('\\', '/') + "/tool/run.js\" --x " + small + "\\gone\\y";
                Check.True(DiskScan.HeldBy(script, new[] { new KeyValuePair<string, string>("node", line) }) == null, "found without the full name, so this shows nothing");
                string full = Disk.WithLongNames(line);
                Check.Equal("node", DiskScan.HeldBy(script, new[] { new KeyValuePair<string, string>("node", full) }));
                Check.True(full.EndsWith(@"A Long Folder Name\gone\y"), full);
            });
        }

        [Test("A project too big to look through is not called idle")]
        static void TooBig()
        {
            Home(home =>
            {
                for (int i = 0; i < 20; i++) Put(home, @"code\big\src" + i + @"\a.js", 10, 90);
                int was = ProjectScan.MaxLooked;
                string root = Path.Combine(home, "code"), big = Path.Combine(root, "big");
                try
                {
                    Check.True((Now - ProjectScan.LastActivity(big, root, "")).TotalDays > 80, "idle, when all of it was seen");
                    ProjectScan.MaxLooked = 5;
                    Check.True((Now - ProjectScan.LastActivity(big, root, "")).TotalDays < 1, "called idle unseen");
                }
                finally { ProjectScan.MaxLooked = was; }
            });
        }

        [Test("The Recycle Bin and rows with a caution are never safe to choose for someone")]
        static void Cautions()
        {
            foreach (string id in new[] { "trash", "npx", "temp", "nuget", "go-modules", "test-browsers", "crash-dumps" }) Check.True(Row(@"C:\none", id).Caution != null, id);
        }

        [Test("An old node_modules is found, and a folder of that name without a manifest is not")]
        static void Projects()
        {
            Home(home =>
            {
                Put(home, @"Projects\old\package.json", 10, 90);
                Put(home, @"Projects\old\node_modules\a\b.js", 4000, 90);
                Put(home, @"Projects\mystery\node_modules\a.js", 10, 90);
                Put(home, @"Projects\live\package.json", 10, 90);
                Put(home, @"Projects\live\src\a.ts");
                Put(home, @"Projects\live\node_modules\a.js", 10, 90);
                Age(Path.Combine(home, "Projects"), 90);
                List<DiskItem> found = ProjectScan.Scan(ProjectScan.Roots(home), 30, Now, () => false);
                Check.Same(new[] { "old" }, found.Select(i => i.Name));
                Check.Equal(4000UL, found[0].Bytes);
                Check.True(ProjectScan.Verify(found[0], 30, Now, Disk.Resolve) == null, "refused");
            });
        }

        [Test("In a monorepo a recent commit keeps every package's node_modules")]
        static void Monorepo()
        {
            Home(home =>
            {
                Put(home, @"Projects\mono\.git\index");
                Put(home, @"Projects\mono\packages\a\package.json", 10, 400);
                Put(home, @"Projects\mono\packages\a\node_modules\x.js", 10, 400);
                Age(Path.Combine(home, "Projects"), 400);
                Check.Equal(0, ProjectScan.Scan(ProjectScan.Roots(home), 30, Now, () => false).Count);
            });
        }

        [Test("A project that changed after the scan is refused at the last moment")]
        static void Revived()
        {
            Home(home =>
            {
                Put(home, @"Projects\old\package.json", 10, 90);
                Put(home, @"Projects\old\node_modules\b.js", 10, 90);
                Age(Path.Combine(home, "Projects"), 90);
                DiskItem item = ProjectScan.Scan(ProjectScan.Roots(home), 30, Now, () => false).Single();
                Put(home, @"Projects\old\index.ts");
                Check.Equal("changed recently", ProjectScan.Verify(item, 30, Now, Disk.Resolve));
                File.Delete(Path.Combine(home, @"Projects\old\package.json"));
                Check.Equal("its manifest is gone", ProjectScan.Verify(item, 30, Now, Disk.Resolve));
            });
        }

        [Test("A project folder replaced by a link is refused")]
        static void ReplacedByLink()
        {
            Home(home =>
            {
                Put(home, @"Projects\old\package.json", 10, 90);
                Put(home, @"Projects\old\node_modules\b.js", 10, 90);
                Age(Path.Combine(home, "Projects"), 90);
                DiskItem item = ProjectScan.Scan(ProjectScan.Roots(home), 30, Now, () => false).Single();
                Directory.Delete(item.Path, true);
                Put(home, @"Documents\thesis.docx");
                Junction(item.Path, Path.Combine(home, "Documents"));
                Check.Equal("a link is involved", ProjectScan.Verify(item, 30, Now, Disk.Resolve));
            });
        }

        [Test("Large files are listed, virtual disks, mail stores and fresh downloads are not")]
        static void Large()
        {
            Home(home =>
            {
                Put(home, @"Downloads\film.mov", 50000, 10);
                Put(home, @"Downloads\small.txt", 10, 10);
                Put(home, @"Downloads\vm.vhdx", 50000, 10);
                Put(home, @"Downloads\mail.pst", 50000, 10);
                Put(home, @"Downloads\arriving.zip", 50000);
                var found = LargeFileScan.Scan(new[] { Path.Combine(home, "Downloads") }, 20000, Now, () => false);
                Check.Same(new[] { "film.mov" }, found.Select(i => i.Name));
                Check.True(LargeFileScan.Verify(found[0], Now, Disk.Resolve) == null, "refused");
                Put(home, @"Downloads\film.mov", 60000, 5);
                Check.Equal("changed since the scan", LargeFileScan.Verify(found[0], Now, Disk.Resolve));
            });
        }

        private static string Digest(char c) { return new string(c, 64); }
        private static void Ollama(string home, string model, params char[] blobs)
        {
            string file = Put(home, @".ollama\models\manifests\registry.ollama.ai\library\" + model.Replace(':', '\\'));
            File.WriteAllText(file, "{\"layers\":[" + string.Join(",", blobs.Select(b => "{\"digest\":\"sha256:" + Digest(b) + "\"}")) + "]}");
            File.SetLastWriteTimeUtc(file, Now.AddDays(-2));
        }

        [Test("An Ollama model's size is what removing it frees, and shared files stay")]
        static void SharedBlobs()
        {
            Home(home =>
            {
                foreach (char c in "abc") Put(home, @".ollama\models\blobs\sha256-" + Digest(c), 1000 * (c - 'a' + 1), 2);
                Ollama(home, "llama3:8b", 'a', 'b');
                Ollama(home, "llama3:fine", 'a', 'c');
                var found = ModelScan.Scan(home, Now, () => false);
                Check.Same(new[] { "llama3:fine", "llama3:8b" }, found.Select(i => i.Name));
                Check.Equal(3000UL, found[0].Bytes);
                Check.True(!found.SelectMany(i => i.Parts).Any(p => p.EndsWith(Digest('a'))), "a shared file is in the list");
                Check.True(ModelScan.Verify(found[0], home, Now, Disk.Resolve) == null, "refused");
                Ollama(home, "new:1", 'c');
                Check.Equal("changed since the scan", ModelScan.Verify(found[0], home, Now, Disk.Resolve));
            });
        }

        [Test("One Ollama manifest that cannot be read, and none is listed")]
        static void BrokenManifest()
        {
            Home(home =>
            {
                Put(home, @".ollama\models\blobs\sha256-" + Digest('a'), 1000, 2);
                Ollama(home, "good:1", 'a');
                string broken = Put(home, @".ollama\models\manifests\registry.ollama.ai\library\broken\1");
                Check.Equal(0, ModelScan.Scan(home, Now, () => false).Count);
                // Nor when one is somewhere else, behind a link.
                File.Delete(broken);
                Check.Equal(1, ModelScan.Scan(home, Now, () => false).Count);
                Directory.CreateDirectory(Path.Combine(home, "elsewhere"));
                Junction(Path.Combine(home, @".ollama\models\manifests\registry.ollama.ai\library\moved"), Path.Combine(home, "elsewhere"));
                Check.Equal(0, ModelScan.Scan(home, Now, () => false).Count);
            });
        }

        [Test("Hugging Face folder names are read back")]
        static void HuggingFace()
        {
            Check.Equal("org/name", ModelScan.HuggingFaceName("models--org--name"));
            Check.Equal("gpt2", ModelScan.HuggingFaceName("models--gpt2"));
            Check.Equal(null, ModelScan.HuggingFaceName("version.txt"));
        }

        [Test("What is recycled leaves its place")]
        static void Recycling()
        {
            Home(home =>
            {
                string f = Put(home, "boost-test-recycle-me.txt", 10);
                Check.True(Disk.Recycle(new[] { f }), "refused");
                Check.True(!File.Exists(f), "still there");
            });
        }
    }

    /// <summary>Against the real system, but only ever on processes these tests start themselves.</summary>
    public static class LiveTests
    {
        private static readonly string Self = Assembly.GetExecutingAssembly().Location;

        public static Process Start(string file, string arguments)
        {
            return Process.Start(new ProcessStartInfo(file, arguments) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetDirectoryName(file) });
        }
        private static Proc Find(int pid) { return Processes.Snapshot().FirstOrDefault(p => p.Pid == pid); }
        public static bool Until(Func<bool> done)
        {
            for (int i = 0; i < 100; i++) { if (done()) return true; Thread.Sleep(50); }
            return false;
        }
        private static void With(Action<Process, ProcessKey> test)
        {
            Process p = Start(Self, "--sleep");
            try { test(p, Find(p.Id).Key); } finally { if (!p.HasExited) p.Kill(); p.WaitForExit(); }
        }

        [Test("The process table knows this process, its owner and its parent")]
        static void Table()
        {
            Proc me = Find(Process.GetCurrentProcess().Id);
            Check.True(me != null && me.Mine && me.Path.Equals(Self, StringComparison.OrdinalIgnoreCase), "path or owner");
            Check.Equal(Process.GetCurrentProcess().StartTime.ToFileTimeUtc(), me.Start);
            Check.True(me.Private > 1048576 && me.WorkingSet >= me.Private, "memory");
            Check.True(!me.Suspended, "says it is suspended");
        }

        [Test("Pausing stops a process, resuming wakes it")]
        static void Pause()
        {
            With((p, key) =>
            {
                Check.True(Processes.Suspend(key), "not paused");
                Check.True(Until(() => Find(p.Id).Suspended), "not seen as paused");
                Check.True(Processes.Resume(key), "not resumed");
                Check.True(Until(() => !Find(p.Id).Suspended), "still paused");
            });
        }

        [Test("A pid with another start time is a stranger and is left alone")]
        static void Stranger()
        {
            With((p, key) =>
            {
                var wrong = new ProcessKey(key.Pid, key.Start + 1);
                Check.True(!Processes.End(wrong) && !Processes.Suspend(wrong) && !Processes.Trim(wrong), "acted on a stranger");
                Check.True(!p.HasExited, "ended");
                Check.True(Processes.End(key), "not ended");
                Check.True(p.WaitForExit(5000) && !Processes.IsAlive(key), "still there");
            });
        }

        /// <summary>A program with something to lose: 64 MB it made up, checked when it is asked.</summary>
        public static int Remember()
        {
            var kept = new byte[64 * 1048576];
            new Random(7).NextBytes(kept);
            Console.WriteLine("ready");
            Console.ReadLine();
            var again = new byte[kept.Length];
            new Random(7).NextBytes(again);
            return kept.SequenceEqual(again) ? 0 : 3;
        }

        [Test("Memory taken back from an idle program is really taken, and every byte is there when it wants it again")]
        static void NothingIsLost()
        {
            using (Process p = Process.Start(new ProcessStartInfo(Self, "--remember") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true }))
                try
                {
                    Check.Equal("ready", p.StandardOutput.ReadLine());
                    Proc before = Find(p.Id);
                    Check.True(before.Private > 60 * 1048576, "holds only " + before.Private);
                    Check.True(Processes.Trim(before.Key), "not asked");
                    Check.True(Until(() => Find(p.Id).Private < 20 * 1048576), "still holds " + Find(p.Id).Private);
                    p.StandardInput.WriteLine();
                    Check.True(p.WaitForExit(20000), "did not answer");
                    Check.Equal(0, p.ExitCode);
                }
                finally { if (!p.HasExited) p.Kill(); p.WaitForExit(); }
        }

        [Test("The app in front is somebody else's window, never Boost's own")]
        static void Front()
        {
            Dictionary<int, List<IntPtr>> windows = Processes.Windows();
            int front = Processes.InFront(windows, 0);
            Check.True(front == 0 || windows.ContainsKey(front), "a stranger");
            Check.True(front == 0 || Processes.InFront(windows, front) != front, "took itself");
        }

        [Test("Only an administrator can have Windows' caches cleared")]
        static void AdministratorsOnly()
        {
            bool may = new System.Security.Principal.WindowsPrincipal(System.Security.Principal.WindowsIdentity.GetCurrent()).IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator);
            int got = Caches.Clear(true, false);
            Console.WriteLine("        " + (may ? "as an administrator: " : "as somebody else: ") + got);
            Check.True(may ? got >= 0 : got == Caches.Refused, may + ": " + got);
        }

        [Test("The memory cache is emptied when that is asked for, and the reading still adds up")]
        static void EmptyMemoryCache()
        {
            var meter = new Meter();
            ulong before = meter.Read(Processes.Snapshot()).Cached;
            int got = Caches.Clear(false, true);
            if (got == Caches.Refused) return;
            Check.True(got >= 0, "said " + got);
            MemoryStats m = meter.Read(Processes.Snapshot());
            Console.WriteLine("        cache " + Format.Bytes(before) + ", then " + Format.Bytes(m.Cached) + "; Windows " + m.KernelParts);
            Check.True(m.Cached < before / 2, "the cache stayed");
            Check.True(m.Kernel > 0 && m.Kernel < m.Used, "Windows");
        }

        [Test("A figure larger than the memory in use is not shown as Windows'")]
        static void Impossible()
        {
            Check.Equal(6UL, MemoryStats.Holds(10, 1, 2, 3));
            Check.Equal(4UL, MemoryStats.Holds(10, 1, 60, 3));
            Check.Equal(1UL, MemoryStats.Holds(10, 1, 60, ulong.MaxValue));
            Check.Equal(0UL, MemoryStats.Holds(0, 1, 2, 3));
            // Three pages below zero, as Windows gives it: 16384 GB.
            const ulong GB = 1UL << 30, below = ((1UL << 32) - 3) * 4096;
            Check.Equal(16383UL, below / GB);
            Check.Equal(0UL, MemoryStats.Counted(below, 16 * GB));
            Check.Equal(GB, MemoryStats.Counted(GB, 16 * GB));
        }

        [Test("A reading that cannot be true is noticed, and an ordinary one is not")]
        static void Odd()
        {
            const ulong GB = 1UL << 30;
            var m = new MemoryStats { Total = 16 * GB, Available = 9 * GB, App = 5 * GB, Kernel = 1 * GB, Cached = 6 * GB, Free = 3 * GB };
            Check.Equal(null, m.Odd(1 * GB));
            Check.True(m.Odd(17 * GB).StartsWith("Windows' own memory. Total 16.0"), m.Odd(17 * GB));
            m.App = 14 * GB;
            Check.True(m.Odd(1 * GB).StartsWith("The parts are more"), "parts");
            Check.Equal(null, new Meter().Read(Processes.Snapshot()).Impossible);
        }

        [Test("Neither itself nor a protected process can be acted on")]
        static void Protected()
        {
            Check.True(!Processes.Suspend(Find(Process.GetCurrentProcess().Id).Key), "itself");
            // Only asked whether it could act: nothing is sent to it even if this fails.
            foreach (Proc p in Processes.Snapshot().Where(p => p.Name == "explorer.exe" || p.Name == "dwm.exe")) Check.True(!Processes.IsAlive(p.Key), p.Name);
        }

        [Test("The folder and command line of a process are read")]
        static void Details()
        {
            With((p, key) =>
            {
                Check.True(Path.GetDirectoryName(Self).Equals(Processes.Folder(p.Id), StringComparison.OrdinalIgnoreCase), "folder: " + Processes.Folder(p.Id));
                Check.Equal("--sleep", Processes.SplitArguments(Processes.CommandLine(p.Id)).Last());
            });
            Check.Equal(0, Processes.SplitArguments("").Length);
        }

        [Test("The memory reading adds up")]
        static void Memory()
        {
            var meter = new Meter();
            MemoryStats m = meter.Read(Processes.Snapshot());
            Thread.Sleep(300);
            m = meter.Read(Processes.Snapshot());
            Check.True(m.Total > 1UL << 30 && m.Available < m.Total && m.CommitLimit >= m.Total / 2, "totals");
            Check.True(m.Cached > 0 && m.Kernel > 0 && m.App > 0, "a part is missing: cached " + m.Cached + ", kernel " + m.Kernel);
            Check.True(m.App + m.Kernel + m.Compressed + m.Cached + m.Free < m.Total * 1.1, "more than there is");
            Check.True(meter.Processor >= 0 && meter.Processor <= 1, "processor");
        }

        [Test("Services can be listed")]
        static void ServiceList() { Check.True(Processes.Services() != null && Processes.Services().Count > 5, "none"); }

        [Test("A server whose starter has gone is found with its folder, and can be quit")]
        static void RealStray()
        {
            string folder = Path.Combine(Disk.Resolve(Path.GetTempPath()), "boost-stray-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(folder);
            string node = Path.Combine(folder, "node.exe");
            File.Copy(Self, node);
            Process running = null;
            try
            {
                // Started by a process that ends at once, as when a terminal is closed.
                Start(Self, "--start \"" + node + "\" --sleep").WaitForExit();
                Proc p = null;
                Check.True(Until(() => (p = Processes.Snapshot().FirstOrDefault(x => x.Path.Equals(node, StringComparison.OrdinalIgnoreCase))) != null), "did not start");
                running = Process.GetProcessById(p.Pid);
                var none = new HashSet<string>();
                DateTime later = DateTime.UtcNow.AddMinutes(2);
                Check.True(!StrayScan.Find(DateTime.UtcNow, none).Any(s => s.Id.Equals(p.Key)), "listed at once");
                Stray stray = StrayScan.Find(later, none).FirstOrDefault(s => s.Id.Equals(p.Key));
                Check.True(stray != null, "not found");
                Check.True(folder.Equals(stray.Folder, StringComparison.OrdinalIgnoreCase), "folder: " + stray.Folder);
                Check.True(!StrayScan.Find(later, new HashSet<string> { p.Path }).Any(s => s.Id.Equals(p.Key)), "kept, and listed");
                Check.Equal(1, StrayScan.Quit(new[] { stray }, later, none));
                Check.True(running.WaitForExit(5000), "still running");
            }
            finally
            {
                if (running != null && !running.HasExited) running.Kill();
                Until(() => { try { Directory.Delete(folder, true); return true; } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; } });
            }
        }

        [Test("A process whose starter is still there is not a stray")]
        static void NotStray()
        {
            With((p, key) => Check.True(!StrayScan.Find(DateTime.UtcNow.AddMinutes(2), new HashSet<string>()).Any(s => s.Id.Equals(key)), "listed"));
        }
    }
}
