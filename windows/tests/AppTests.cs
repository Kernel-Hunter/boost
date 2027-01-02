using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Boost
{
    /// <summary>How processes become "an app", and what may be uninstalled or scanned.</summary>
    public static class AppListTests
    {
        private static readonly Dictionary<int, List<IntPtr>> None = new Dictionary<int, List<IntPtr>>();
        private static Proc P(int pid, int ppid, string path, long start = 0, bool mine = true)
        {
            return new Proc { Pid = pid, Ppid = ppid, Path = path, Name = Path.GetFileName(path), Start = start == 0 ? pid : start, Private = 10, Mine = mine };
        }
        private static List<AppItem> Build(Dictionary<int, List<IntPtr>> windows, params Proc[] all)
        {
            return AppList.Build(all.ToList(), windows, new Dictionary<ProcessKey, double>(), Path.GetFileNameWithoutExtension);
        }
        private static Dictionary<int, List<IntPtr>> Windows(params int[] pids) { return pids.ToDictionary(p => p, p => new List<IntPtr> { new IntPtr(p) }); }

        [Test("Helpers count towards the app that started them, whatever they are called")]
        static void Helpers()
        {
            List<AppItem> apps = Build(Windows(10), P(10, 1, @"C:\a\editor.exe"), P(11, 10, @"C:\a\editor.exe"), P(12, 11, @"C:\node\node.exe"));
            Check.Equal(1, apps.Count);
            Check.Equal(3, apps[0].Members.Count);
            Check.Equal(30UL, apps[0].Bytes);
            Check.Equal(Category.App, apps[0].Category);
        }

        [Test("A browser opened from a chat is not closed with the chat")]
        static void OwnWindow()
        {
            List<AppItem> apps = Build(Windows(10, 11), P(10, 1, @"C:\chat\chat.exe"), P(11, 10, @"C:\web\browser.exe"));
            Check.Equal(2, apps.Count);
        }

        [Test("What a terminal or the desktop started stands on its own")]
        static void Launched()
        {
            List<AppItem> apps = Build(None, P(10, 1, @"C:\Windows\explorer.exe"), P(11, 10, @"C:\a\a.exe"), P(12, 1, @"C:\t\WindowsTerminal.exe"), P(13, 12, @"C:\b\b.exe"));
            Check.Equal(4, apps.Count);
        }

        [Test("A dead parent's number, given to another program, adopts nobody")]
        static void Reused()
        {
            Check.Equal(2, Build(None, P(10, 1, @"C:\new\new.exe", 500), P(11, 10, @"C:\old\old.exe", 100)).Count);
        }

        [Test("A process that ended while it was being read, and so has no path, does not stop the list")]
        static void NoPath()
        {
            Check.Equal(3, Build(Windows(11), P(10, 1, @"C:\a\a.exe"), P(11, 10, ""), P(12, 1, @"C:\b\b.exe")).Count);
        }

        [Test("Parents that form a circle do not hang the list")]
        static void Circle() { Check.True(Build(None, P(10, 11, @"C:\a\a.exe", 5), P(11, 10, @"C:\b\b.exe", 5)).Count > 0, "nothing"); }

        [Test("Windows' own and other people's programs are never offered, with a window or without")]
        static void NotMine()
        {
            foreach (AppItem i in Build(Windows(10, 11, 12), P(10, 1, @"C:\Windows\explorer.exe"), P(11, 1, @"C:\a\a.exe", 0, false), P(12, 1, "", 0, false)))
                Check.Equal(Category.System, i.Category);
        }

        [Test("Another user's copy of the same program is never part of mine")]
        static void SameProgram()
        {
            List<AppItem> apps = Build(None, P(10, 1, @"C:\a\a.exe"), P(11, 1, @"C:\a\a.exe", 0, false));
            Check.Equal(1, apps.Single(i => i.Category != Category.System).Members.Count);
            Check.Equal(11, apps.Single(i => i.Category == Category.System).Members.Single().Pid);
        }

        [Test("An uninstaller is only started when the file it names is there")]
        static void Uninstallers()
        {
            Func<string, bool> all = f => true;
            Check.Same(new[] { @"C:\Program Files\A B\un.exe", "/S" }, Installed.Parse("\"C:\\Program Files\\A B\\un.exe\" /S", all));
            // Without quotes Windows itself would try C:\Program.exe first.
            Check.Same(new[] { @"C:\Program Files\A B\un.exe", "/S" }, Installed.Parse(@"C:\Program Files\A B\un.exe /S", all));
            Check.True(Installed.Parse("\"C:\\gone\\un.exe\"", f => false) == null, "not there");
            Check.True(Installed.Parse("rundll32.exe dfshim.dll,ShArpMaintain x", all) == null, "from anywhere");
            Check.True(Installed.Parse("\"C:\\never closed", all) == null, "an open quote");
            Check.True(Installed.Parse("powershell -c x", all) == null, "a command");
            Check.True(Installed.Parse("cmd /c \"C:\\App\\un.exe\"", all) == null, "a quote in the middle");
        }

        [Test("An MSI entry that says install, which opens a repair, is turned into an uninstall")]
        static void Msi()
        {
            string[] c = Installed.Parse("MsiExec.exe /I{1234}", f => true);
            Check.Equal("/X{1234}", c[1]);
            Check.True(Path.IsPathRooted(c[0]), "msiexec from anywhere");
        }

        [Test("Installed apps are read from this PC, with a name each")]
        static void Real()
        {
            List<Installed> apps = Installed.All();
            Check.True(apps.All(a => a.Name.Length > 0 && a.Command.Length > 0), "an empty one");
        }

        [Test("An app that claims to be bigger than all that is on the disks has no known size")]
        static void Claims()
        {
            Check.Equal(0UL, Installed.Believable(383, 175));
            Check.Equal(4UL, Installed.Believable(4, 175));
        }

        [Test("A scan cannot be pointed at a whole drive, the home folder or Windows")]
        static void Roots()
        {
            Func<string, bool> ok = p => ProjectScan.IsAcceptableRoot(p, @"C:\Users\me");
            foreach (string no in new[] { @"C:\", @"D:\", @"C:\Users", @"C:\Users\me", @"C:\Users\me\", @"C:\Users\me\AppData\Local", @"C:\Windows\Temp", @"C:\Program Files\x", @"C:\Users\other\code", @"\\server\share" }) Check.True(!ok(no), no);
            foreach (string yes in new[] { @"D:\code", @"C:\dev", @"C:\Users\me\stuff\code" }) Check.True(ok(yes), yes);
        }

        [Test("Start with Windows is written with quotes, starts in the background, and is taken out again")]
        static void Startup()
        {
            string real = Engine.RunKey, approved = Engine.ApprovedKey, mine = @"Software\Boost-test-" + Guid.NewGuid().ToString("N");
            Engine.RunKey = mine;
            Engine.ApprovedKey = mine + @"\Approved";
            try
            {
                UiTests.Sta(() =>
                {
                    var engine = new Engine();
                    Check.True(!engine.StartsWithWindows, "on before it was switched on");
                    engine.StartsWithWindows = true;
                    using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(mine)) Check.Equal("\"" + Program.Self + "\" --background", (string)k.GetValue("Boost"));
                    Check.True(engine.StartsWithWindows, "not on");
                    // What Task Manager writes when it is switched off and on there.
                    using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(mine + @"\Approved"))
                    {
                        k.SetValue("Boost", new byte[] { 3, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8 }, Microsoft.Win32.RegistryValueKind.Binary);
                        Check.True(!engine.StartsWithWindows, "on, and switched off in Task Manager");
                        k.SetValue("Boost", new byte[] { 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, Microsoft.Win32.RegistryValueKind.Binary);
                        Check.True(engine.StartsWithWindows, "off, and switched on in Task Manager");
                        k.SetValue("Boost", new byte[] { 3, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8 }, Microsoft.Win32.RegistryValueKind.Binary);
                        engine.StartsWithWindows = true;
                        Check.True(engine.StartsWithWindows, "switched on in Boost, and still off for Windows");
                    }
                    engine.StartsWithWindows = false;
                    engine.StartsWithWindows = false;
                    Check.True(!engine.StartsWithWindows, "still on");
                });
            }
            finally { Engine.RunKey = real; Engine.ApprovedKey = approved; Microsoft.Win32.Registry.CurrentUser.DeleteSubKeyTree(mine, false); }
        }

        [Test("A Keep list or settings file that is locked at the start is not taken for an empty one, and is not overwritten")]
        static void LockedFiles()
        {
            string keep = Path.Combine(Program.Data, "keep.txt"), settings = Path.Combine(Program.Data, "settings.txt");
            var item = new AppItem { Id = @"C:\a\other.exe", Name = "Other", Path = @"C:\a\other.exe", Category = Category.App };
            File.WriteAllText(keep, "C:\\a\\kept.exe\r\n");
            File.WriteAllText(settings, "theme=Plum\r\n");
            try
            {
                Engine e;
                using (new FileStream(keep, FileMode.Open, FileAccess.Read, FileShare.None))
                using (new FileStream(settings, FileMode.Open, FileAccess.Read, FileShare.None))
                {
                    e = new Engine();
                    Check.True(!e.CanTouch(item), "it may be a kept one, and nobody can tell");
                    e.ToggleKeep(item);
                }
                e.Settings.Set("dark", "0");
                Check.Equal("theme=Plum\r\n", File.ReadAllText(settings));
                Check.Equal("C:\\a\\kept.exe\r\n", File.ReadAllText(keep));
                e.ReadKeep();
                Check.True(e.CanTouch(item) && e.Keep.Contains(@"C:\a\kept.exe"), "still not read");
            }
            finally { File.Delete(keep); File.Delete(settings); Look.Theme = Look.Themes[0]; Look.Accent = "Mint"; Look.Dark = true; Look.Matte = Look.Simple = false; }
        }

        [Test("Settings come back as they were, and a broken line does no harm")]
        static void SettingsFile()
        {
            string file = Path.Combine(Program.Data, "test-settings.txt");
            var s = new Settings(file);
            s.Set("theme", "Plum=x");
            s.Set("alerts", true);
            File.AppendAllText(file, "nonsense\r\n=\r\nidleDays=many\r\n");
            s = new Settings(file);
            Check.Equal("Plum=x", s.Get("theme", ""));
            Check.True(s.On("alerts") && !s.On("hotkey"), "switches");
            Check.Equal(30, s.Number("idleDays", 30));
        }
    }

    /// <summary>The engine with real processes, all of them started here.</summary>
    public static class EngineTests
    {
        private static readonly string Self = System.Reflection.Assembly.GetExecutingAssembly().Location;

        /// <summary>
        /// A window to be asked to close, off the screen. The stubborn one says no, like an
        /// editor with unsaved work. The cloaked one is hidden the way Windows hides what is
        /// on another virtual desktop.
        /// </summary>
        public static void ShowWindow(string kind)
        {
            var w = new Window { Title = "Boost test window", Left = -9000, Top = 0, Width = 200, Height = 100, WindowStartupLocation = WindowStartupLocation.Manual, ShowActivated = false, ShowInTaskbar = false };
            w.Closing += (s, e) => e.Cancel = kind == "--window-stubborn";
            int yes = 1;
            if (kind == "--window-cloaked") w.SourceInitialized += (s, e) => Native.DwmSetWindowAttribute(new System.Windows.Interop.WindowInteropHelper(w).Handle, 13, ref yes, 4);
            var end = new DispatcherTimer { Interval = TimeSpan.FromSeconds(60) };
            end.Tick += (s, e) => Environment.Exit(0);
            end.Start();
            new Application().Run(w);
        }

        /// <summary>Stands in for Boost: pauses one program and is then killed by the test.</summary>
        public static void Hold(string path)
        {
            UiTests.Sta(() =>
            {
                var engine = new Engine { IsActive = () => true };        // or it reads only every ten seconds
                engine.Start();
                UiTests.Pump(() => engine.Items.Any(i => i.Id.Equals(path, StringComparison.OrdinalIgnoreCase)), 10);
                engine.Pause(engine.Items.Where(i => i.Id.Equals(path, StringComparison.OrdinalIgnoreCase)));
                Thread.Sleep(60000);
            });
        }

        /// <summary>A program of its own name, started by one that ends at once, so it belongs to nobody.</summary>
        public static void With(string arguments, Action<string, ProcessKey, Process> test)
        {
            // One copy for all of them: the virus scanner reads each new program before it may start.
            string exe = Path.Combine(Disk.Resolve(Program.Data), "sleeper.exe");
            if (!File.Exists(exe)) File.Copy(Self, exe);
            Process running = null;
            try
            {
                LiveTests.Start(Self, "--start \"" + exe + "\" " + arguments).WaitForExit();
                Proc p = null;
                Check.True(LiveTests.Until(() => (p = Processes.Snapshot().FirstOrDefault(x => x.Path.Equals(exe, StringComparison.OrdinalIgnoreCase))) != null), "did not start");
                running = Process.GetProcessById(p.Pid);
                // Held open, or the exit code is lost with the process.
                GC.KeepAlive(running.Handle);
                test(exe, p.Key, running);
            }
            finally
            {
                if (running != null && !running.HasExited) { running.Kill(); running.WaitForExit(); }
                Check.True(LiveTests.Until(() => !Processes.Snapshot().Any(x => x.Path.Equals(exe, StringComparison.OrdinalIgnoreCase))), "one is left over");
            }
        }

        public static bool Asleep(ProcessKey key) { Proc p = Processes.Snapshot().FirstOrDefault(x => x.Key.Equals(key)); return p != null && p.Suspended; }

        public static void Listed(string arguments, Action<Engine, AppItem, ProcessKey, Process, List<string>> test)
        {
            With(arguments, (path, key, process) => UiTests.Sta(() =>
            {
                var engine = new Engine { IsActive = () => true };        // or it reads only every ten seconds
                var said = new List<string>();
                engine.Said += said.Add;
                engine.Start();
                AppItem item = null;
                bool window = arguments.StartsWith("--window");
                Check.True(UiTests.Pump(() => (item = engine.Items.FirstOrDefault(i => i.Id.Equals(path, StringComparison.OrdinalIgnoreCase) && (!window || i.Windows.Count > 0))) != null, 15), "not in the list");
                try { test(engine, item, key, process, said); } finally { engine.ResumeAll(); }
            }));
        }

        [Test("An app with a window is asked to close, and closes")]
        static void Close()
        {
            Listed("--window", (engine, item, key, process, said) =>
            {
                Check.Equal(Category.App, item.Category);
                engine.Close(new List<AppItem> { item }, false);
                Check.True(UiTests.Pump(() => engine.Busy == null && said.Count > 0, 15), "never finished");
                Check.True(process.HasExited && said.Last().StartsWith("Closed "), said.Last());
                Check.Equal(0, process.ExitCode);       // 1 would mean it was ended, not asked
            });
        }

        [Test("An app on another virtual desktop is asked to close like any other, and not ended")]
        static void OtherDesktop()
        {
            Listed("--window-cloaked", (engine, item, key, process, said) =>
            {
                int hidden;
                Check.True(Native.DwmGetWindowAttribute(item.Windows[0], 14, out hidden, 4) == 0 && hidden != 0, "the window is not hidden, so this shows nothing");
                Check.Equal(Category.App, item.Category);
                engine.Close(new List<AppItem> { item }, false);
                Check.True(UiTests.Pump(() => engine.Busy == null && process.HasExited, 15), "still there");
                Check.Equal(0, process.ExitCode);
            });
        }

        [Test("A paused app is woken before it is asked to close, or it could not answer")]
        static void ClosePaused()
        {
            Listed("--window", (engine, item, key, process, said) =>
            {
                engine.Pause(new[] { item });
                Check.True(LiveTests.Until(() => Asleep(key)), "not paused");
                engine.Close(new List<AppItem> { item }, false);
                Check.True(UiTests.Pump(() => engine.Busy == null && process.HasExited, 15), "still there");
            });
        }

        [Test("An app that refuses, for unsaved work, stays open and Boost says so. Force Quit ends it")]
        static void Stubborn()
        {
            Listed("--window-stubborn", (engine, item, key, process, said) =>
            {
                engine.Close(new List<AppItem> { item }, false);
                Check.True(UiTests.Pump(() => engine.Busy == null && said.Count > 0, 15), "never finished");
                Check.True(!process.HasExited && said.Last().Contains("still open"), said.Last());
                engine.Close(new List<AppItem> { item }, true);
                Check.True(UiTests.Pump(() => process.HasExited, 15), "Force Quit did not end it");
            });
        }
    }

    /// <summary>In a group of its own, so that it runs beside the closing.</summary>
    public static class PauseTests
    {
        [Test("Paused and resumed from the list, with the note for the watchdog written and cleared")]
        static void Pause()
        {
            EngineTests.Listed("--sleep", (engine, item, key, process, said) =>
            {
                Check.Equal(Category.Background, item.Category);
                engine.Updates.Pretend(News.Ready, new Version(9, 0, 0));
                Check.True(engine.Updates.IsQuiet, "an update would never install by itself");
                engine.Pause(new[] { item });
                // Restarting would wake it.
                Check.True(!engine.Updates.IsQuiet, "an update would restart Boost and wake what is paused");
                Check.True(engine.IsPaused(item) && LiveTests.Until(() => EngineTests.Asleep(key)), "not paused: " + string.Join("; ", said));
                Check.Same(new[] { key }, Lease.Read(Program.LeaseFile));
                // Windows counts pauses. A second one would need a second resume.
                engine.Pause(new[] { item });
                engine.Resume(new[] { item });
                Check.True(said.Last().StartsWith("Resumed "), said.Last());
                Check.True(!engine.IsPaused(item) && LiveTests.Until(() => !EngineTests.Asleep(key)), "still paused");
                Check.Equal(0, Lease.Read(Program.LeaseFile).Count);
            });
        }

        [Test("If Boost is killed, what it paused wakes up by itself")]
        static void Watchdog()
        {
            EngineTests.With("--sleep", (path, key, process) =>
            {
                Process boost = LiveTests.Start(Program.Self, "--hold \"" + path + "\"");
                try
                {
                    for (int i = 0; i < 400 && !EngineTests.Asleep(key); i++) Thread.Sleep(50);
                    Check.True(EngineTests.Asleep(key), "was never paused");
                }
                finally { boost.Kill(); boost.WaitForExit(); }
                Check.True(LiveTests.Until(() => !EngineTests.Asleep(key)), "still paused after Boost was killed");
            });
        }

        [Test("What was still paused when the power went is resumed at the next start")]
        static void PowerCut()
        {
            EngineTests.With("--sleep", (path, key, process) => UiTests.Sta(() =>
            {
                Check.True(Processes.Suspend(key), "not paused");
                Lease.Write(Program.LeaseFile, new[] { key });
                new Engine().Recover();
                Check.True(LiveTests.Until(() => !EngineTests.Asleep(key)), "still paused");
                Check.True(!File.Exists(Program.LeaseFile), "the note stayed");
            }));
        }

        [Test("A kept app cannot be paused or closed, not even when it was ticked before")]
        static void Kept()
        {
            EngineTests.Listed("--sleep", (engine, item, key, process, said) =>
            {
                engine.Selected.Add(item.Id);
                engine.ToggleKeep(item);
                Check.Equal(0, engine.Ticked.Count);
                engine.Pause(new[] { item });
                engine.Close(new List<AppItem> { item }, true);
                Check.True(!engine.IsPaused(item) && !process.HasExited, "it was touched");
                engine.ToggleKeep(item);
            });
        }
    }

    /// <summary>Scanning and removing the way the screens do it, in a made-up home folder. The bin's own row is never ticked: it would be the real one.</summary>
    public static class CleaningTests
    {
        private static void Scanned(Action<string> fill, Action<string, Engine, DiskState, List<string>> test)
        {
            DiskTests.Home(home =>
            {
                fill(home);
                UiTests.Sta(() =>
                {
                    var engine = new Engine { IsActive = () => true };        // or it reads only every ten seconds
                    var said = new List<string>();
                    engine.Said += said.Add;
                    engine.Start();
                    var disk = new DiskState(engine, home);
                    disk.Scan();
                    Check.True(UiTests.Pump(() => disk.Scanned && !disk.Scanning, 60), "the scan did not finish: " + string.Join("; ", said));
                    test(home, engine, disk, said);
                });
            });
        }

        [Test("Cleaning a row removes that row's files and no others, and counts them once")]
        static void Clean()
        {
            Scanned(home =>
            {
                DiskTests.Put(home, @"AppData\Local\pip\Cache\http\a", 3000);
                DiskTests.Put(home, @"AppData\Local\npm-cache\_cacache\b", 2000);
                DiskTests.Put(home, @"Documents\thesis.docx", 4000);
            }, (home, engine, disk, said) =>
            {
                ulong before = disk.Removed;
                CleanupTarget pip = disk.Caches.Single(c => c.Id == "python");
                Check.Equal(3000UL, pip.Bytes);
                disk.Clean(new List<CleanupTarget> { pip });
                Check.True(UiTests.Pump(() => said.Count > 0 && engine.Busy == null && !disk.Scanning, 60), "never finished");
                Check.Equal(before + 3000, disk.Removed);
                Check.True(!disk.Caches.Any(c => c.Id == "python") && disk.Caches.Any(c => c.Id == "js"), "the list was not read again");
                Check.True(File.Exists(Path.Combine(home, @"AppData\Local\npm-cache\_cacache\b")) && File.Exists(Path.Combine(home, @"Documents\thesis.docx")), "something else went");
            });
        }

        [Test("A fault is sent once, without anything personal, and only when that is allowed")]
        static void FaultReports()
        {
            DiskTests.Home(home =>
            {
                var sent = new List<string>();
                bool answers = false;
                var r = new Reports(home, "PC, 16 GB, 8 threads", json => { if (!answers) return false; sent.Add(json); return true; });
                Exception e;
                try { File.ReadAllText(Path.Combine(home, "secret name.txt")); e = null; } catch (IOException x) { e = x; }
                r.Error(e, false);
                Check.Equal(0, Directory.GetFiles(home).Length);        // not allowed yet, so not even noted
                r.On = true;
                r.Error(e, false);
                r.Send();
                Check.Equal(0, sent.Count);                             // no connection
                answers = true;
                r.Send();
                r.Error(e, false);
                r.Send();
                Check.Equal(1, sent.Count);
                Check.True(sent[0].Contains("System.IO.FileNotFoundException") && sent[0].Contains("ReadAllText"), sent[0]);
                Check.True(!sent[0].Contains("secret") && !sent[0].Contains(Environment.UserName + "\\"), "personal: " + sent[0]);
                Check.True(sent[0].StartsWith("{\"app\":\"Boost\",\"version\":\"") && sent[0].Contains("\"kind\":\"crash\""), sent[0]);
                for (int i = 0; i < 20; i++) r.Note("freeze", "Screen " + (char)('a' + i), false);
                r.Send();
                Check.Equal(5, sent.Count);
                r.Note("freeze", "Waited 4.5 seconds", false);
                int files = Directory.GetFiles(home).Length;
                r.Note("freeze", "Waited 9 seconds", false);
                Check.Equal(files, Directory.GetFiles(home).Length);    // the same fault
                Check.Equal("\"a\\\"\\\\\\u000a\\u00e9\"", Reports.Quote("a\"\\\n\u00e9"));
            });
        }

        [Test("Boost says that it reports faults before it does, and the switch stops it")]
        static void ReportsAreAnnounced()
        {
            UiTests.Sta(() =>
            {
                var engine = new Engine();
                engine.Settings.Set("reportsTold", "0");
                engine.Reporting = true;
                Check.True(!engine.Reports.On, "before it was said");
                engine.ToldAboutReports();
                Check.True(engine.Reports.On && new Engine().Reports.On, "after");
                engine.Reporting = false;
                Check.True(!engine.Reports.On && !new Engine().Reports.On, "turned off");
                engine.Reporting = true;
            });
        }

        [Test("A drive counts only once it is chosen, and that is remembered")]
        static void ChosenDrive()
        {
            UiTests.Sta(() =>
            {
                var engine = new Engine { DiskTotal = 1000, DiskFree = 400 };
                DiskState disk = engine.Disk;
                var main = new Drive { Root = @"C:\", Name = "C", Total = 1000, Free = 400, IsMain = true };
                var data = new Drive { Root = @"Q:\", Name = "Q", Total = 5000, Free = 100 };
                disk.Drives = new List<Drive> { main, data };
                Check.True(disk.LooksOn(main) && !disk.LooksOn(data), "chosen by itself");
                Check.Equal(1000UL, disk.Total);
                disk.LookOn(data, true);
                disk.LookOn(data, true);
                Check.Equal(6000UL, disk.Total);
                Check.Equal(500UL, disk.Free);
                Check.True(new Engine().Disk.LooksOn(data), "forgotten");
                // Pulled out: it no longer counts, and is still chosen when it comes back.
                disk.Drives = new List<Drive> { main };
                Check.Equal(1000UL, disk.Total);
                disk.LookOn(data, false);
                Check.True(!new Engine().Disk.LooksOn(data), "stayed");
            });
        }

        [Test("A project you went back to after the scan is not moved, and Boost says why")]
        static void Refused()
        {
            Scanned(home =>
            {
                DiskTests.Put(home, @"code\site\package.json", 10, 90);
                DiskTests.Put(home, @"code\site\node_modules\x\index.js", 5000, 90);
                DiskTests.Age(Path.Combine(home, "code"), 90);
            }, (home, engine, disk, said) =>
            {
                DiskItem site = disk.Projects.Single();
                DiskTests.Put(home, @"code\site\new.js", 10);
                disk.Recycle(new List<DiskItem> { site });
                Check.True(UiTests.Pump(() => said.Count > 0 && engine.Busy == null, 30), "never finished");
                Check.True(said.Last().Contains("Not moved: site: changed recently"), said.Last());
                Check.True(Directory.Exists(site.Path) && disk.Projects.Count == 1, "it went");
            });
        }

        [Test("A scan that was stopped shows nothing, not half")]
        static void Stopped()
        {
            DiskTests.Home(home => UiTests.Sta(() =>
            {
                DiskTests.Put(home, @"AppData\Local\pip\Cache\a", 3000);
                var engine = new Engine { IsActive = () => true };        // or it reads only every ten seconds
                var said = new List<string>();
                engine.Said += said.Add;
                engine.Start();
                var disk = new DiskState(engine, home);
                disk.Scan();
                disk.Stop();
                Check.True(UiTests.Pump(() => !disk.Scanning, 60), "did not stop");
                Check.True(!disk.Scanned && disk.Caches.Count == 0 && said.Contains("Scan stopped."), "half a scan");
            }));
        }
    }

    // Groups run side by side, and pressing everything takes longest, so it is five.
    public static class PressMemoryTests
    {
        [Test("Everything on the Memory screen can be pressed")]
        static void Memory() { UiTests.PressAll(30, "memory"); }
    }
    public static class PressDiskTests
    {
        [Test("Everything on the disk overview and its caches can be pressed")]
        static void Disk() { UiTests.PressAll(40, "disk-overview", "disk-caches"); }
    }
    public static class PressFilesTests
    {
        [Test("Everything on the projects, files, models and apps screens can be pressed")]
        static void Files() { UiTests.PressAll(50, "disk-projects", "disk-large", "disk-models", "disk-apps"); }
    }
    public static class PressOtherTests
    {
        [Test("Everything on Left Running, on the locked screens and in the first settings can be pressed")]
        static void Other() { UiTests.PressAll(40, "strays", "pro|battery", "disk-pro|docker", "settings-general", "settings-look"); }
    }
    public static class PressSettingsTests
    {
        [Test("Everything in the other settings can be pressed")]
        static void Others() { UiTests.PressAll(60, "settings-free", "settings-cleaning", "settings-alerts", "settings-kept", "settings-about", "settings-updates"); }
    }

    /// <summary>The screens, with made-up figures and off the screen.</summary>
    public static class UiTests
    {
        public static void Sta(Action act)
        {
            Exception failed = null;
            var t = new Thread(() =>
            {
                SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext());
                // Nothing glides: a test looks at once.
                Look.Still = true;
                try { act(); } catch (Exception e) { failed = e; }
            });
            t.SetApartmentState(ApartmentState.STA);
            t.Start();
            t.Join();
            if (failed != null) throw new Exception(failed.Message + "\n" + failed.StackTrace);
        }

        /// <summary>Lets the window thread work until something is true.</summary>
        public static bool Pump(Func<bool> done, double seconds)
        {
            DateTime end = DateTime.UtcNow.AddSeconds(seconds);
            while (!done())
            {
                if (DateTime.UtcNow > end) return false;
                Dispatcher.CurrentDispatcher.Invoke(DispatcherPriority.ApplicationIdle, new Action(() => { }));
                Thread.Sleep(15);
            }
            return true;
        }
        private static void Settle(Window w) { Dispatcher.CurrentDispatcher.Invoke(DispatcherPriority.ApplicationIdle, new Action(() => { })); w.UpdateLayout(); }

        private static readonly string[] Screens = { "memory", "strays", "disk-overview", "disk-caches", "disk-projects", "disk-large", "disk-models", "disk-apps", "disk-pro|docker", "pro|battery", "settings-general", "settings-look", "settings-free", "settings-cleaning", "settings-alerts", "settings-kept", "settings-about", "settings-updates" };
        private static void Open(MainWindow w, string screen)
        {
            string[] at = screen.Split('-');
            w.Open(at[0], at.Length > 1 ? at[1] : null);
            Settle(w);
        }
        private static MainWindow Window(Engine e)
        {
            return new MainWindow(e) { WindowStartupLocation = WindowStartupLocation.Manual, Left = -9000, Top = 0, Width = 1180, Height = 800, ShowInTaskbar = false, ShowActivated = false };
        }
        private static List<ButtonBase> Buttons(Window w) { return MainWindow.Below((DependencyObject)w.Content).OfType<ButtonBase>().Where(b => b.IsVisible).ToList(); }
        private static void Press(ButtonBase b)
        {
            var check = b as CheckBox;
            // The way a screen reader ticks a box. It raises no Click.
            if (check != null) ((System.Windows.Automation.Provider.IToggleProvider)new System.Windows.Automation.Peers.CheckBoxAutomationPeer(check)).Toggle();
            else b.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent));
        }

        /// <summary>Presses every button and tick box of these screens, and answers what it asks with yes.</summary>
        public static void PressAll(int atLeast, params string[] screens)
        {
            Sta(() =>
            {
                int pressed = 0;
                foreach (string screen in screens)
                {
                    MainWindow w = Window(Pictures.Sample());
                    Open(w, screen);
                    for (int i = 0; i < Buttons(w).Count; i++)
                    {
                        ButtonBase b = Buttons(w)[i];
                        string name = AutomationProperties.GetName(b);
                        // The three in the corner act on the window itself.
                        if (!b.IsEnabled || (b.Width == 42 && b.Height == 56)) continue;
                        try
                        {
                            Press(b);
                            Settle(w);
                            // A question lies on top, and its last button is the yes.
                            List<ButtonBase> now = Buttons(w);
                            if (now.Any(x => AutomationProperties.GetName(x) == "Cancel")) { Press(now.Last()); Settle(w); }
                            // And the sheet for a word to the maker, which has a test of its own.
                            ButtonBase shut = now.FirstOrDefault(x => AutomationProperties.GetName(x) == "Close this");
                            if (shut != null) { Press(shut); Settle(w); }
                        }
                        catch (Exception e) { throw new Exception(screen + ", \"" + name + "\": " + e); }
                        pressed++;
                        Open(w, screen);
                    }
                    w.Close();
                }
                Program.Quitting = false;
                Look.Theme = Look.Themes[0]; Look.Accent = "Mint"; Look.Dark = true; Look.Matte = Look.Simple = false;
                Check.True(pressed >= atLeast, "only " + pressed);
            });
        }

        [Test("Whatever can be pressed has a name a screen reader can say")]
        static void Named()
        {
            Sta(() =>
            {
                MainWindow w = Window(Pictures.Sample());
                foreach (string screen in Screens)
                {
                    Open(w, screen);
                    foreach (ButtonBase b in Buttons(w)) Check.True(AutomationProperties.GetName(b).Length > 0, screen + " has one without");
                }
                w.Close();
            });
        }

        [Test("Nothing sticks out of the smallest window")]
        static void Smallest()
        {
            Sta(() =>
            {
                MainWindow w = Window(Pictures.Sample());
                w.Width = 940; w.Height = 600;
                foreach (string screen in Screens)
                {
                    Open(w, screen);
                    foreach (ButtonBase b in Buttons(w))
                    {
                        Rect r = b.TransformToAncestor((Visual)w.Content).TransformBounds(new Rect(b.RenderSize));
                        Check.True(r.Left >= 0 && r.Right <= ((FrameworkElement)w.Content).ActualWidth + 1, screen + ": " + AutomationProperties.GetName(b) + " " + r);
                    }
                }
                w.Close();
            });
        }

        [Test("Every sign can be drawn, fills its square and stays inside it")]
        static void Signs()
        {
            Sta(() =>
            {
                Check.True(Sign.All.Count() > 50, "only " + Sign.All.Count());
                foreach (string sign in Sign.All)
                {
                    var v = new DrawingVisual();
                    using (DrawingContext dc = v.RenderOpen()) Sign.Draw(dc, sign, new Rect(0, 0, 24, 24), Brushes.Black, 1.9);
                    Rect b = v.ContentBounds;
                    Check.True(!b.IsEmpty && Math.Max(b.Width, b.Height) > 9, sign + " is too small: " + b);
                    Check.True(b.Left > -1 && b.Top > -1 && b.Right < 25 && b.Bottom < 25, sign + " sticks out: " + b);
                }
            });
        }

        [Test("The wheel goes as far as Windows says, and a touchpad only as far as the fingers")]
        static void Wheel()
        {
            Check.Equal(54.0, MainWindow.WheelStep(-120, 3, 500));
            Check.Equal(13.5, MainWindow.WheelStep(-30, 3, 500));
            Check.Equal(-450.0, MainWindow.WheelStep(120, -1, 500));
            Sta(() =>
            {
                MainWindow w = Window(Pictures.Sample());
                Open(w, "memory");
                ScrollViewer v = MainWindow.Below((DependencyObject)w.Content).OfType<ScrollViewer>().First(x => x.ScrollableHeight > 100);
                Action<int> turn = d => { v.RaiseEvent(new MouseWheelEventArgs(Mouse.PrimaryDevice, 0, d) { RoutedEvent = UIElement.PreviewMouseWheelEvent }); Settle(w); };
                turn(-8);
                double one = v.VerticalOffset;
                Check.True(one > 0 && one < 20, "a small step went " + one);
                turn(-100000);
                Check.Equal(v.ScrollableHeight, v.VerticalOffset);
                turn(100000);
                Check.Equal(0.0, v.VerticalOffset);
                Check.Equal(PanningMode.VerticalOnly, v.PanningMode);
                w.Close();
            });
        }

        [Test("The wheel goes down and all the way back up, in one turn or in thirty, gliding or not")]
        static void Glides()
        {
            foreach (bool still in new[] { false, true }) Sta(() =>
            {
                Look.Still = still;
                try
                {
                    MainWindow w = Window(Pictures.Sample());
                    Open(w, "memory");
                    Func<ScrollViewer> view = () => MainWindow.Below((DependencyObject)w.Content).OfType<ScrollViewer>().First(x => x.ScrollableHeight > 100);
                    Action<int, int> turn = (d, times) => { for (int i = 0; i < times; i++) view().RaiseEvent(new MouseWheelEventArgs(Mouse.PrimaryDevice, 0, d) { RoutedEvent = UIElement.PreviewMouseWheelEvent }); };
                    foreach (int times in new[] { 1, 30 })
                        for (int again = 0; again < 2; again++)
                        {
                            turn(-3600 / times, times);
                            Check.True(Pump(() => view().VerticalOffset >= view().ScrollableHeight - 0.5, 3), (still ? "still, " : "") + times + " down: " + view().VerticalOffset);
                            Pump(() => false, 0.4);
                            turn(3600 / times, times);
                            Check.True(Pump(() => view().VerticalOffset < 0.5, 3), (still ? "still, " : "") + times + " up: " + view().VerticalOffset);
                            Pump(() => false, 0.4);
                        }
                    w.Close();
                }
                finally { Look.Still = true; }
            });
        }

        [Test("A bar glides for a change one can see, and is simply right for a small one")]
        static void QuietBars()
        {
            Sta(() =>
            {
                Look.Still = false;
                try
                {
                    var bar = new Meterbar(Look.NamedFill("Mint", 1));
                    var w = new Window { Content = bar, Left = -9000, Top = 0, Width = 300, Height = 80, ShowInTaskbar = false, ShowActivated = false, WindowStartupLocation = WindowStartupLocation.Manual };
                    w.Show();
                    Check.True(Pump(() => bar.IsLoaded, 3), "never loaded");
                    bar.Set(0.50);
                    Check.True(bar.HasAnimatedProperties, "a big change did not glide");
                    Pump(() => false, 0.7);
                    bar.Set(0.51);
                    Check.True(!bar.HasAnimatedProperties, "a small change glides");
                    bar.Set(0.80);
                    Check.True(bar.HasAnimatedProperties, "the next big change did not glide");
                    w.Close();
                }
                finally { Look.Still = true; }
            });
        }

        [Test("Everything in the menus can be chosen")]
        static void Menus()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                MainWindow w = Window(e);
                Open(w, "memory");
                AppItem app = e.Items.First(e.CanTouch);
                int done = 0;
                foreach (Func<List<UI.Item>> menu in new Func<List<UI.Item>>[] { w.MoreActions, w.SortChoices, () => w.RowActions(app), w.FolderChoices })
                    // The last first: what the first does to an app takes the others away.
                    for (int i = menu().Count - 1; i >= 0; i--)
                    {
                        UI.Item item = menu()[i];
                        if (item == null || item.Do == null) continue;
                        Check.True(item.Title.Length > 0, "one without a name");
                        item.Do();
                        Settle(w);
                        ButtonBase no = Buttons(w).FirstOrDefault(b => AutomationProperties.GetName(b) == "Cancel");
                        if (no != null) { Press(no); Settle(w); }
                        Open(w, "memory");
                        done++;
                    }
                Check.True(done >= 10, "only " + done);
                Check.True(UI.Menu(w.SortChoices()).Items.Count == w.SortChoices().Count, "the menu leaves some out");
                w.Close();
            });
        }

        [Test("The address of a word to the maker is never too long, and holds what was written")]
        static void Issue()
        {
            string a = MainWindow.IssueAddress("Problem", "Memory", "It stops & starts #1\nmore", "Windows 10");
            Check.True(a.StartsWith("https://github.com/Kernel-Hunter/boost/issues/new?title="), a);
            Check.True(Uri.UnescapeDataString(a).Contains("[Problem] Memory: It stops & starts #1") && Uri.UnescapeDataString(a).Contains("Windows 10"), a);
            Check.True(!a.Substring(a.IndexOf("title=")).Contains("#"), "what comes after a # would be lost");
            // Pairs that make one letter, and an odd one before them so that every cut falls between two.
            string long1 = "x" + string.Concat(Enumerable.Repeat("\uD83D\uDE00", 40000));
            Check.True(MainWindow.IssueAddress("Idea", "Everything", long1, "d").Length <= 7520, "too long");
            Check.True(MainWindow.IssueAddress("Idea", "Everything", "", null).Length < 300, "nothing written");
        }

        [Test("The sheet for a word to the maker opens, keeps what was typed, and closes")]
        static void Sheet()
        {
            Sta(() =>
            {
                MainWindow w = Window(Pictures.Sample());
                Open(w, "memory");
                Action<string> press = name => { Press(Buttons(w).Last(b => AutomationProperties.GetName(b) == name)); Settle(w); };
                Func<TextBox> box = () => MainWindow.Below((DependencyObject)w.Content).OfType<TextBox>().First(t => t.AcceptsReturn);
                press("Report a problem or an idea");
                Check.True(!Buttons(w).First(b => AutomationProperties.GetName(b) == "Continue on GitHub").IsEnabled, "nothing to send yet");
                box().Text = "The list jumps";
                press("Kind: Idea");
                Check.Equal("The list jumps", box().Text);
                press("Show");
                press("Continue on GitHub");
                press("Done");
                Check.True(Buttons(w).All(b => AutomationProperties.GetName(b) != "Done"), "still open");
                w.Close();
            });
        }

        private static double Light(Color c)
        {
            Func<byte, double> f = b => { double v = b / 255.0; return v <= 0.03928 ? v / 12.92 : Math.Pow((v + 0.055) / 1.055, 2.4); };
            return 0.2126 * f(c.R) + 0.7152 * f(c.G) + 0.0722 * f(c.B);
        }
        private static double Contrast(Brush text, Brush on)
        {
            Color t = ((SolidColorBrush)text).Color, b = ((SolidColorBrush)on).Color;
            double a = t.A / 255.0;
            Func<byte, byte, byte> mix = (x, y) => (byte)(x * a + y * (1 - a));
            double l = Light(Color.FromRgb(mix(t.R, b.R), mix(t.G, b.G), mix(t.B, b.B))), g = Light(b);
            return (Math.Max(l, g) + 0.05) / (Math.Min(l, g) + 0.05);
        }

        [Test("Text can be read in every theme, light and dark, at the 4.5 to 1 the guidelines ask for")]
        static void Readable()
        {
            foreach (Look.ThemeColors t in Look.Themes)
                foreach (bool dark in new[] { true, false })
                {
                    Look.Theme = t; Look.Dark = dark; Look.Matte = true;
                    string where = t.Name + (dark ? " dark" : " light");
                    Check.True(Contrast(Look.Ink, Look.Card) >= 4.5 && Contrast(Look.Quiet, Look.Card) >= 4.5, where + " text");
                    foreach (string a in Look.Accents.Keys)
                    {
                        Check.True(Contrast(Look.Named(a), Look.Card) >= 4.5, where + " " + a + " " + Contrast(Look.Named(a), Look.Card));
                        Check.True(Contrast(Brushes.Black, Look.NamedFill(a, 1)) >= 4.5, a + " under black");
                    }
                }
            Look.Theme = Look.Themes[0]; Look.Dark = true; Look.Matte = false;
        }

        [Test("Text can be read in the high contrast themes of Windows, whatever was chosen in Boost")]
        static void HighContrast()
        {
            Func<Color[]> was = Look.Contrast;
            Func<string, Color> c = s => (Color)ColorConverter.ConvertFromString(s);
            try
            {
                foreach (Color[] theme in new[] { new[] { c("#202020"), c("#FFFFFF") }, new[] { c("#FFFAEF"), c("#3D3D3D") }, new[] { c("#2D3236"), c("#FFFFFF") }, new[] { c("#000000"), c("#FFFFFF") } })
                    foreach (bool dark in new[] { true, false })
                    {
                        Color[] now = theme;
                        Look.Contrast = () => now;
                        Look.Dark = dark;
                        string where = theme[0] + (dark ? " dark" : " light");
                        Check.True(Contrast(Look.Ink, Look.Card) >= 7 && Contrast(Look.Quiet, Look.Card) >= 7, where + " text");
                        Check.True(Contrast(Look.Ink, Look.Solid(Look.Ground)) >= 7, where + " text on the window");
                        Check.True(Contrast(Look.Paper, Look.Ink) >= 7, where + " text on a chosen button");
                        foreach (string a in Look.Accents.Keys) Check.True(Contrast(Look.Named(a), Look.Card) >= 4.5, where + " " + a);
                        Sta(() =>
                        {
                            // And drawn, because a colour made in the screens themselves would not show above.
                            MainWindow w = Window(Pictures.Sample());
                            foreach (string screen in Screens)
                            {
                                Open(w, screen);
                                foreach (TextBlock t in MainWindow.Below((DependencyObject)w.Content).OfType<TextBlock>().Where(t => t.IsVisible && t.Text.Length > 0))
                                {
                                    Brush on = Behind(t);
                                    Check.True(Contrast(t.Foreground, on) >= 4.5, where + " " + screen + ": " + t.Text + " is " + t.Foreground + " on " + on);
                                }
                                // The guidelines ask 3 to 1 of a sign.
                                foreach (Mark m in MainWindow.Below((DependencyObject)w.Content).OfType<Mark>().Where(m => m.IsVisible))
                                    Check.True(Contrast(m.Foreground, Behind(m)) >= 3, where + " " + screen + ": the sign " + m.Picture + " is " + m.Foreground + " on " + Behind(m));
                            }
                            w.Close();
                        });
                    }
            }
            finally { Look.Contrast = was; Look.Dark = true; }
        }

        /// <summary>The nearest colour under a text that is not see-through.</summary>
        private static Brush Behind(DependencyObject at)
        {
            var over = new List<Color>();
            for (DependencyObject d = VisualTreeHelper.GetParent(at); d != null; d = VisualTreeHelper.GetParent(d))
            {
                var b = d as Border; var p = d as Panel; var c = d as Control;
                var fill = (b != null ? b.Background : p != null ? p.Background : c != null ? c.Background : null) as SolidColorBrush;
                // A button paints its background with a part beside the text, not above it.
                if (fill == null || fill.Color.A == 0) continue;
                over.Add(fill.Color);
                if (fill.Color.A == 255) break;
            }
            Color result = Look.Ground;
            for (int i = over.Count - 1; i >= 0; i--)
            {
                double a = over[i].A / 255.0;
                result = Color.FromRgb((byte)(over[i].R * a + result.R * (1 - a)), (byte)(over[i].G * a + result.G * (1 - a)), (byte)(over[i].B * a + result.B * (1 - a)));
            }
            return new SolidColorBrush(result);
        }

        [Test("Closing the window hides it, and closes it for good only while quitting")]
        static void ClosingHides()
        {
            Sta(() =>
            {
                // A real engine, never started, so that this is the path a person takes.
                var w = Window(new Engine());
                w.Show();
                w.Close();
                Check.True(!w.IsVisible, "still there");
                w.Show();                               // would throw if it had really closed
                Program.Quitting = true;
                bool closed = false;
                w.Closed += (s, e) => closed = true;
                w.Close();
                Program.Quitting = false;
                Check.True(closed, "did not close");
            });
        }

        [Test("The panel by the clock draws, and follows the figures")]
        static void PanelDraws()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                Window p = Tray.Panel(e, Window(e));
                p.Left = -9000;
                p.ShowActivated = false;
                p.Show();
                Settle(p);
                e.Memory.Available = 100 * 1048576;
                ((Action)p.Tag)();
                Check.True(MainWindow.Below((DependencyObject)p.Content).OfType<TextBlock>().Any(t => t.Text == "Out of room"), "did not follow");
                p.Close();
            });
        }

        [Test("An update is said in the window, in Settings and by the clock, and Later puts it away")]
        static void UpdateShown()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                MainWindow w = Window(e);
                Open(w, "settings-updates");
                Window p = Tray.Panel(e, w);
                p.Left = -9000;
                p.ShowActivated = false;
                p.Show();
                Func<Window, string, bool> has = (where, name) => Buttons(where).Any(b => AutomationProperties.GetName(b) == name);
                Action<News> now = news => { e.Updates.Pretend(news, new Version(2, 0, 0)); e.Touch(); ((Action)p.Tag)(); Settle(w); Settle(p); };
                now(News.None);
                Check.True(has(w, "Check Now") && !has(w, "Restart Now") && !has(p, "Restart Now") && !has(p, "Update"), "something without an update");
                now(News.Available);
                Check.True(!has(w, "Check Now") && has(p, "Update"), "available");
                Check.Equal(2, Buttons(w).Count(b => AutomationProperties.GetName(b) == "Update"));
                now(News.Downloading);
                Check.True(!has(w, "Update") && !Buttons(w).Single(b => AutomationProperties.GetName(b) == "Check Now").IsEnabled, "downloading");
                now(News.Ready);
                Check.True(has(w, "Restart and Update") && has(w, "Restart Now") && has(p, "Restart Now"), "ready");
                Press(Buttons(w).Single(b => AutomationProperties.GetName(b) == "Later"));
                ((Action)p.Tag)();
                Settle(w); Settle(p);
                Check.True(!has(w, "Restart Now"), "the card stays");
                Check.True(has(w, "Restart and Update") && has(p, "Restart Now"), "nowhere to find it again");
                now(News.Updated);
                Check.True(MainWindow.Below((DependencyObject)w.Content).OfType<TextBlock>().Any(t => t.IsVisible && t.Text == "Updated to 2.0.0"), "does not say so afterwards");
                Check.True(!has(p, "Restart Now"), "still offered");
                p.Close();
                w.Close();
            });
        }

        [Test("A tick made by a screen reader counts like one made by hand")]
        static void SpokenTick()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                e.Selected.Clear();
                MainWindow w = Window(e);
                Open(w, "memory");
                Press(Buttons(w).OfType<CheckBox>().First(c => AutomationProperties.GetName(c) == "Music"));
                Check.Same(new[] { "Music" }, e.Ticked.Select(i => i.Name));
                w.Close();
            });
        }

        [Test("Two things that do the same to something else are told apart, or the keyboard would land on the wrong one")]
        static void Told()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                // Two files of one name, and an app that is kept.
                e.Disk.Large = new List<DiskItem> { new DiskItem { Name = "setup.exe", Path = @"C:\a\setup.exe", Bytes = 9, Detail = "", Kind = "file" }, new DiskItem { Name = "setup.exe", Path = @"C:\b\setup.exe", Bytes = 9, Detail = "", Kind = "file" } };
                e.Keep.Add(@"C:\a\one.exe"); e.Keep.Add(@"C:\b\two.exe");
                MainWindow w = Window(e);
                foreach (string screen in Screens.Where(s => s != "disk"))
                {
                    Open(w, screen);
                    foreach (var same in Buttons(w).Where(b => b.IsVisible && MainWindow.KeyOf(b).Length > 0).GroupBy(MainWindow.KeyOf))
                        Check.True(same.Count() == 1, screen + " has " + same.Count() + " called " + same.Key);
                }
                w.Close();
            });
        }

        [Test("A question keeps what lies behind it out of reach, and gives the keyboard back to what asked")]
        static void Question()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                MainWindow w = Window(e);
                Open(w, "strays");
                Press(Buttons(w).First(b => AutomationProperties.GetName(b) == "Choose All"));
                Settle(w);
                ButtonBase quit = Buttons(w).First(b => AutomationProperties.GetName(b) == "Quit");
                string key = MainWindow.KeyOf(quit);
                Check.True(w.FocusOn(key, 0), "could not be given the focus");
                int before = e.StrayList.Count;
                Press(quit);
                Settle(w);
                List<string> open = Buttons(w).Where(b => b.IsEnabled && b.IsVisible).Select(b => AutomationProperties.GetName(b)).ToList();
                Check.Same(new[] { "Cancel", "Quit" }, open);
                ButtonBase cancel = Buttons(w).First(b => AutomationProperties.GetName(b) == "Cancel");
                Check.True(AutomationProperties.GetHelpText(cancel).Contains("not saved"), "the question is not read out");
                Press(cancel);
                Settle(w);
                Check.Equal(before, e.StrayList.Count);
                Check.True(Buttons(w).Count(b => b.IsEnabled && b.IsVisible) > 5, "still out of reach");
                Check.Equal(key, MainWindow.KeyOf((DependencyObject)FocusManager.GetFocusedElement(w)));
                w.Close();
            });
        }

        [Test("Resume names what it resumes: the ticked ones, or all when none of them is paused")]
        static void ResumeSays()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                MainWindow w = Window(e);
                Func<string> shown = () => { Settle(w); return string.Join(",", Buttons(w).Where(b => b.IsVisible && (AutomationProperties.GetName(b) == "Resume" || AutomationProperties.GetName(b) == "Resume All")).Select(b => AutomationProperties.GetName(b))); };
                AppItem one = e.Items.First(e.CanTouch), other = e.Items.Where(e.CanTouch).Skip(1).First();
                e.ResumeAll();
                e.Selected.Clear();
                Open(w, "memory");
                Check.Equal("", shown());
                e.Pause(new[] { one });
                Check.Equal("Resume All", shown());
                e.Selected.Add(other.Id); e.Touch();
                Check.Equal("Resume All", shown());
                e.Selected.Add(one.Id); e.Touch();
                Check.Equal("Resume", shown());
                w.Close();
            });
        }

        [Test("A screen drawn anew leaves the keyboard where it was, and the tick too")]
        static void FocusStays()
        {
            Sta(() =>
            {
                Engine e = Pictures.Sample();
                MainWindow w = Window(e);
                Open(w, "strays");
                CheckBox box = Buttons(w).OfType<CheckBox>().First();
                string name = AutomationProperties.GetName(box);
                Check.True(w.FocusOn(MainWindow.KeyOf(box), 0), "could not be given the focus");
                Press(box);
                Settle(w);
                Check.True(FocusManager.GetFocusedElement(w) == box, "the tick itself took it away");
                e.Touch();
                Settle(w);
                Check.True(Buttons(w).OfType<CheckBox>().First().IsChecked == true, "the tick is gone");
                var now = FocusManager.GetFocusedElement(w) as FrameworkElement;
                Check.True(now != null && now != box && AutomationProperties.GetName(now) == name, "it went to " + now);
                w.Close();
            });
        }
    }
}
