using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

[assembly: AssemblyTitle("Boost")]
[assembly: AssemblyProduct("Boost")]
[assembly: AssemblyDescription("Boost")]
[assembly: AssemblyVersion(Boost.Program.Version + ".0")]

namespace Boost
{
    public static class Program
    {
        public const string Version = "1.9.1";
        public static readonly string Self = Assembly.GetExecutingAssembly().Location;
        /// <summary>BOOST_DATA moves it, so a test run never touches real settings.</summary>
        public static readonly string Data = Environment.GetEnvironmentVariable("BOOST_DATA")
            ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Boost");
        /// <summary>So that closing the window for good is not taken for closing it to the tray.</summary>
        public static bool Quitting;
        public static void Quit() { Quitting = true; if (Application.Current != null) Application.Current.Shutdown(); }
        public static string LeaseFile { get { return Path.Combine(Data, "paused.lease"); } }

        [STAThread]
        public static int Main(string[] args)
        {
            if (args.Length > 0 && args[0] == StrayScan.ProbeArgument) return StrayScan.Probe(args.Skip(1).ToArray());
            if (args.Length == 4 && args[0] == "--watchdog") return Watchdog(int.Parse(args[1]), long.Parse(args[2]), args[3]);
            if (args.Length > 0 && args.All(a => a == Caches.Argument || a == Caches.EverythingArgument)) return Caches.Clear(args.Contains(Caches.Argument), args.Contains(Caches.EverythingArgument));
            if (args.Length >= 2 && args[0] == "--pictures") return Pictures.Draw(args[1], args.Skip(2).ToArray());

            Updates.WaitForOld(args);
            // One per data folder: two would each resume what the other paused.
            string id = "Boost-" + Data.ToLowerInvariant().Replace('\\', '/');
            bool first;
            using (var only = new Mutex(true, "Local\\" + id, out first))
            using (var show = new EventWaitHandle(false, EventResetMode.AutoReset, "Local\\" + id + "-show"))
            {
                if (!first)
                {
                    // Windows only lets the program in front hand the front to another, and right now that is this one.
                    Native.AllowSetForegroundWindow(-1);
                    show.Set();
                    return 0;
                }
                var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                var engine = new Engine();
                string lastError = null;
                app.DispatcherUnhandledException += (s, e) =>
                {
                    // Written down here in full. What may be sent is less, see Reports.
                    e.Handled = true;
                    // One that comes back every second is written and said once.
                    string error = e.Exception.ToString();
                    if (error == lastError) return;
                    lastError = error;
                    engine.Reports.Error(e.Exception, true);
                    try { File.AppendAllText(Path.Combine(Data, "errors.log"), DateTime.UtcNow.ToString("s") + "Z " + error + "\r\n\r\n"); } catch (IOException) { } catch (UnauthorizedAccessException) { }
                    engine.Say("Something went wrong in Boost. Details are in errors.log.");
                };
                AppDomain.CurrentDomain.UnhandledException += (s, e) => { var end = e.ExceptionObject as Exception; if (end != null) engine.Reports.Error(end, false); };
                engine.Recover();
                var window = new MainWindow(engine);
                var tray = new Tray(engine, window);
                app.SessionEnding += (s, e) => { Quitting = engine.Updates.Ending = true; engine.ResumeAll(); };
                app.Exit += (s, e) => { engine.ResumeAll(); engine.SaveHistory(); tray.Dispose(); engine.Updates.InstallAtExit(); };
                ThreadPool.RegisterWaitForSingleObject(show, (s, late) => app.Dispatcher.BeginInvoke(new Action(window.Bring)), null, -1, false);
                engine.Start();
                Task.Run(() => engine.Reports.Send());
                engine.Reports.Watch(app.Dispatcher, () => window.Screen);
                window.Activated += (s, e) => engine.Updates.LookIfDue();
                app.Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, new Action(engine.Updates.Start));
                if (!args.Contains("--background")) window.Bring();
                app.Run();
                GC.KeepAlive(only);
            }
            return 0;
        }

        /// <summary>
        /// Waits for Boost to end, however it ends, and wakes what the lease still
        /// names. A crash or Task Manager skips every goodbye Boost could say itself.
        /// </summary>
        private static int Watchdog(int pid, long start, string lease)
        {
            try
            {
                using (Process boost = Process.GetProcessById(pid))
                    if (boost.StartTime.ToFileTimeUtc() == start) boost.WaitForExit();
            }
            catch (ArgumentException) { }           // gone already
            catch (InvalidOperationException) { }
            foreach (ProcessKey key in Lease.Read(lease)) Processes.Resume(key);
            try { File.Delete(lease); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            return 0;
        }
    }

    /// <summary>Settings as key=value lines, so they can be read and mended by hand.</summary>
    public sealed class Settings
    {
        private readonly string file;
        private readonly Dictionary<string, string> values = new Dictionary<string, string>();
        public Settings(string file)
        {
            string[] lines = file == null ? new string[0] : Lines(file);
            // One that cannot be read, because a backup or a virus scanner holds it, is
            // left alone: writing it now would replace all that is in it.
            this.file = lines == null ? null : file;
            foreach (string line in lines ?? new string[0])
            {
                int i = line.IndexOf('=');
                if (i > 0) values[line.Substring(0, i)] = line.Substring(i + 1);
            }
        }
        /// <summary>What a file says: nothing when it is not there, and null when it cannot be read.</summary>
        public static string[] Lines(string file)
        {
            try { return File.Exists(file) ? File.ReadAllLines(file) : new string[0]; }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
        }
        public string Get(string key, string otherwise) { string v; return values.TryGetValue(key, out v) ? v : otherwise; }
        public bool On(string key) { return Get(key, "") == "1"; }
        public int Number(string key, int otherwise) { int n; return int.TryParse(Get(key, ""), out n) ? n : otherwise; }
        public void Set(string key, string value)
        {
            values[key] = value;
            if (file == null) return;
            try { Directory.CreateDirectory(Path.GetDirectoryName(file)); File.WriteAllLines(file, values.OrderBy(v => v.Key).Select(v => v.Key + "=" + v.Value)); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        public void Set(string key, bool on) { Set(key, on ? "1" : "0"); }
    }

    /// <summary>State and actions. Everything public here is called on the window's thread.</summary>
    public sealed class Engine
    {
        public readonly bool Sample;
        public readonly Settings Settings;
        public readonly DiskState Disk;
        public readonly Updates Updates;
        public List<AppItem> Items = new List<AppItem>();
        public MemoryStats Memory = new MemoryStats();
        public double Processor;
        public double? Graphics;
        public ulong DiskFree, DiskTotal;
        public History History = new History();
        public List<Finding> Findings = new List<Finding>();
        public List<Stray> StrayList = new List<Stray>();
        public bool StraysChecked, StrayCheckFailed;
        public readonly HashSet<string> Selected = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public readonly HashSet<ProcessKey> SelectedStrays = new HashSet<ProcessKey>();
        public readonly HashSet<string> Keep = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        /// <summary>What it is doing right now, or null.</summary>
        public string Busy { get; private set; }
        public Func<bool> IsVisible = () => false, IsActive = () => false;

        public event Action Updated = delegate { }, Changed = delegate { };
        public event Action<string> Said = delegate { };
        /// <summary>Title, text, and the screen that a click on it opens.</summary>
        public event Action<string, string, string> Alert = delegate { };

        private readonly string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        private readonly HashSet<ProcessKey> paused = new HashSet<ProcessKey>();
        private readonly Dictionary<string, int> streaks = new Dictionary<string, int>();
        private readonly Dictionary<string, string> names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private readonly Alerts alerts = new Alerts();
        private readonly PageAlerts pageAlerts = new PageAlerts();
        private Dictionary<ProcessKey, long> lastCpu = new Dictionary<ProcessKey, long>();
        private long lastStamp;
        /// <summary>The second is for Free Memory: one set of counters is not to be read from two threads at once.</summary>
        private Meter meter, reclaimMeter;
        private Process watchdog;
        private DispatcherTimer timer;
        private bool reading, strayScanning;
        /// <summary>What broke, for the people who make Boost.</summary>
        public Reports Reports { get; private set; }
        /// <summary>Asked for by the switch, and on until somebody turns it off.</summary>
        public bool Reporting { get { return Settings.Get("reports", "1") == "1"; } set { Settings.Set("reports", value); Reports.On = value && Settings.On("reportsTold"); } }
        /// <summary>The message was on screen, so from now on it may.</summary>
        public void ToldAboutReports() { if (Settings.On("reportsTold")) return; Settings.Set("reportsTold", true); Reports.On = Reporting; }
        private int oddReadings;

        private DateTime lastStrays, lastDisk, lastSave = DateTime.UtcNow;
        private static string KeepFile { get { return Path.Combine(Program.Data, "keep.txt"); } }
        private static string HistoryFile { get { return Path.Combine(Program.Data, "history.txt"); } }

        public Engine(bool sample = false)
        {
            Sample = sample;
            Settings = new Settings(sample ? null : Path.Combine(Program.Data, "settings.txt"));
            Disk = new DiskState(this, home);
            Updates = new Updates(this);
            Native.PerformanceInformation pc;
            bool known = Native.K32GetPerformanceInfo(out pc, System.Runtime.InteropServices.Marshal.SizeOf(typeof(Native.PerformanceInformation)));
            string about = "PC, " + (known ? Math.Round(pc.PhysicalTotal.ToUInt64() * pc.PageSize.ToUInt64() / 1073741824.0) + " GB, " : "") + Environment.ProcessorCount + " threads";
            // With a data folder of its own it is a test, and a test tells nobody.
            Reports = new Reports(Path.Combine(Program.Data, "reports"), about, sample || Environment.GetEnvironmentVariable("BOOST_DATA") != null ? (Func<string, bool>)null : Reports.Post);
            if (sample) return;
            Reports.On = Reporting && Settings.On("reportsTold");
            try { Directory.CreateDirectory(Program.Data); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            ReadKeep();
            try { History = History.Load(HistoryFile); historyRead = true; } catch (IOException) { } catch (UnauthorizedAccessException) { }
            Look.Theme = Look.Themes.FirstOrDefault(t => t.Name == Settings.Get("theme", "Silk")) ?? Look.Themes[0];
            Look.Accent = Look.Accents.ContainsKey(Settings.Get("accent", "Mint")) ? Settings.Get("accent", "Mint") : "Mint";
            Look.Dark = Settings.Get("dark", "1") == "auto" ? WindowsIsDark() : Settings.Get("dark", "1") == "1";
            Look.Matte = Settings.On("matte");
            Look.Simple = Settings.On("simple");
        }

        /// <summary>What the person chose for apps in Windows. Light, where it does not say.</summary>
        public static bool WindowsIsDark()
        {
            using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")) return k != null && Equals(k.GetValue("AppsUseLightTheme"), 0);
        }

        /// <summary>
        /// Until the Keep list has been read nobody can say what is on it, so then nothing
        /// can be closed or paused, and it is tried again with every reading.
        /// </summary>
        public void ReadKeep()
        {
            if (keepRead) return;
            string[] lines = Settings.Lines(KeepFile);
            keepRead = lines != null;
            if (keepRead) Keep.UnionWith(lines.Select(l => l.Trim()).Where(l => l.Length > 0));
        }
        private bool keepRead, historyRead;

        public void Say(string message) { Said(message); }
        /// <summary>Said by Windows, for when nobody is looking at Boost.</summary>
        public void Tell(string title, string text, string where) { Alert(title, text, where); }
        public void Touch() { Changed(); }

        // MARK: Reading

        public void Start()
        {
            meter = new Meter();
            timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
            timer.Tick += (s, e) => Refresh();
            timer.Start();
            Refresh();
            CheckStrays();
        }

        private sealed class Reading { public List<AppItem> Items; public MemoryStats Memory; public Dictionary<ProcessKey, long> Cpu; public long Stamp; public ulong Free, Total; }

        public async void Refresh()
        {
            if (Sample || reading) return;
            reading = true;
            try
            {
                Reading r = await Task.Run(() => Read());
                lastCpu = r.Cpu;
                lastStamp = r.Stamp;
                Items = r.Items;
                Memory = r.Memory;
                Processor = meter.Processor;
                Graphics = meter.Graphics;
                if (r.Total > 0) { DiskFree = r.Free; DiskTotal = r.Total; }
                Take();
            }
            finally { reading = false; }
            // Every second in use, two while in sight, and ten otherwise, to stay off
            // the processor it is supposed to be saving.
            timer.Interval = TimeSpan.FromSeconds(IsActive() ? 1 : IsVisible() ? 2 : 10);
        }

        private Reading Read()
        {
            var r = new Reading { Stamp = Stopwatch.GetTimestamp() };
            List<Proc> all = Processes.Snapshot();
            r.Cpu = all.ToDictionary(p => p.Key, p => p.Cpu);
            double elapsed = (r.Stamp - lastStamp) / (double)Stopwatch.Frequency * 10000000;
            var percent = new Dictionary<ProcessKey, double>();
            foreach (Proc p in all) { long before; if (lastCpu.TryGetValue(p.Key, out before)) percent[p.Key] = Math.Max(0, (p.Cpu - before) / elapsed * 100); }
            r.Items = AppList.Build(all, Processes.Windows(), percent, NameOf);
            r.Memory = meter.Read(all);
            if ((DateTime.UtcNow - lastDisk).TotalSeconds > 30)
            {
                lastDisk = DateTime.UtcNow;
                try { var d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)); r.Free = (ulong)d.AvailableFreeSpace; r.Total = (ulong)d.TotalSize; } catch (IOException) { }
            }
            return r;
        }

        public void DiskChanged() { lastDisk = DateTime.MinValue; Refresh(); }

        private string NameOf(string path)
        {
            string name;
            if (names.TryGetValue(path, out name)) return name;
            try { name = FileVersionInfo.GetVersionInfo(path).FileDescription; } catch (IOException) { } catch (ArgumentException) { }
            if (string.IsNullOrWhiteSpace(name)) name = Path.GetFileNameWithoutExtension(path);
            return names[path] = name.Trim();
        }

        private void Take()
        {
            ReadKeep();
            // One reading can go wrong. Three in a row are a fault.
            oddReadings = Memory.Impossible == null ? 0 : oddReadings + 1;
            if (oddReadings == 3) Reports.Odd(Memory.Impossible);
            foreach (AppItem i in Items.Where(i => i.Category != Category.System))
            {
                int n;
                streaks.TryGetValue(i.Id, out n);
                streaks[i.Id] = i.Cpu >= Diagnosis.BusyCpu ? n + 1 : 0;
            }
            Selected.IntersectWith(Items.Select(i => i.Id));
            if (paused.RemoveWhere(k => !lastCpu.ContainsKey(k)) > 0) WriteLease();
            // Free Memory's own effect is not the PC's.
            if (Busy == null)
            {
                History.Record(DateTime.UtcNow, Memory.Pressure);
                Diagnose();
                if (alerts.Evaluate(Memory.Level != MemoryLevel.Easy, DateTime.UtcNow) && Settings.On("alerts"))
                {
                    AppItem most = Items.Where(CanTouch).OrderByDescending(i => i.Bytes).FirstOrDefault();
                    Alert("Your PC is short on memory", "It has been for over a minute." + (most == null ? "" : " " + most.Name + " is using " + Format.Bytes(most.Bytes) + "."), "memory");
                }
            }
            if (pageAlerts.Evaluate(Memory.PageFileUsed, (ulong)Math.Max(1, Settings.Number("pageGB", 2)) << 30, DateTime.UtcNow) && Settings.On("pageAlerts"))
                Alert("Windows is moving memory to the disk", Format.Bytes(Memory.PageFileUsed) + " is in the page file now. Closing something large helps.", "memory");
            if ((DateTime.UtcNow - lastSave).TotalMinutes > 5) SaveHistory();
            if ((DateTime.UtcNow - lastStrays).TotalSeconds > (IsVisible() ? 60 : 600)) CheckStrays();
            Updated();
        }

        public void Diagnose()
        {
            Findings = Diagnosis.Findings(new Diagnosis.Input
            {
                Memory = Memory, DiskFree = DiskFree, DiskTotal = DiskTotal, Cores = Environment.ProcessorCount,
                StrayCount = StrayList.Count, StrayBytes = StrayList.Aggregate(0UL, (a, s) => a + s.Bytes),
                Apps = Items.Where(i => CanTouch(i) && !IsPaused(i)).Select(i => new Diagnosis.App { Id = i.Id, Name = i.Name, Bytes = i.Bytes, Cpu = i.Cpu, BusyReadings = streaks.ContainsKey(i.Id) ? streaks[i.Id] : 0 }).ToList(),
            });
        }

        public void SaveHistory()
        {
            lastSave = DateTime.UtcNow;
            if (Sample || !historyRead) return;
            try { History.Save(HistoryFile); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }

        // MARK: Apps

        public bool IsKept(AppItem i) { return Keep.Contains(i.Id); }
        public bool CanTouch(AppItem i) { return (Sample || keepRead) && i.Category != Category.System && !IsKept(i) && !Guard.IsProtected(i.Id); }
        public bool IsPaused(AppItem i) { return i.Members.Any(paused.Contains); }
        public bool AnyPaused { get { return paused.Count > 0; } }
        public List<AppItem> Ticked { get { return Items.Where(i => Selected.Contains(i.Id) && CanTouch(i)).ToList(); } }

        public void ToggleKeep(AppItem i)
        {
            if (!Sample && !keepRead) { Say("The Keep list cannot be read just now. Another program is using keep.txt."); return; }
            if (!Keep.Remove(i.Id)) { Keep.Add(i.Id); Selected.Remove(i.Id); }
            if (!Sample) try { File.WriteAllLines(KeepFile, Keep.OrderBy(k => k)); } catch (IOException) { Say("The Keep list could not be saved."); } catch (UnauthorizedAccessException) { Say("The Keep list could not be saved."); }
            Changed();
        }

        /// <summary>
        /// Freezes apps with their helpers. Written down before anything is frozen, and
        /// only with the watchdog running: a pause that a crash could leave behind is
        /// worse than no pause.
        /// </summary>
        public void Pause(IEnumerable<AppItem> apps)
        {
            List<AppItem> list = apps.Where(i => CanTouch(i) && !IsPaused(i)).ToList();
            if (list.Count == 0) return;
            if (Sample) { foreach (AppItem i in list) paused.UnionWith(i.Members); Changed(); return; }
            if (!ArmWatchdog()) { Say("Nothing was paused, because Boost could not make sure it would be resumed."); return; }
            // What Windows itself put to sleep is left out, or it would need waking twice.
            HashSet<ProcessKey> asleep = new HashSet<ProcessKey>(Processes.Snapshot().Where(p => p.Suspended || Guard.IsProtected(p.Path)).Select(p => p.Key));
            var keys = list.SelectMany(i => i.Members).Where(k => !asleep.Contains(k)).ToList();
            paused.UnionWith(keys);
            if (!WriteLease()) { paused.ExceptWith(keys); Say("Nothing was paused, because Boost could not write down what to resume."); return; }
            foreach (ProcessKey k in keys) if (!Processes.Suspend(k)) paused.Remove(k);
            WriteLease();
            List<AppItem> done = list.Where(IsPaused).ToList();
            Say(done.Count == 0 ? "Windows did not allow that to be paused." : "Paused " + Names(done) + ".");
            Changed();
            Refresh();
        }

        public void Resume(IEnumerable<AppItem> apps)
        {
            List<AppItem> list = apps.Where(IsPaused).ToList();
            if (list.Count == 0) return;
            Wake(list);
            Say("Resumed " + Names(list) + ".");
            Changed();
            Refresh();
        }
        public void ResumeAll() { Wake(paused.ToList()); }

        private void Wake(List<AppItem> apps) { Wake(apps.SelectMany(i => i.Members).Where(paused.Contains).ToList()); }
        private void Wake(List<ProcessKey> keys)
        {
            // Helpers first and the app last, the reverse of pausing.
            keys.Reverse();
            foreach (ProcessKey k in keys) { if (!Sample) Processes.Resume(k); paused.Remove(k); }
            if (!Sample && keys.Count > 0) WriteLease();
        }

        private bool WriteLease()
        {
            if (Sample) return true;
            try { Lease.Write(Program.LeaseFile, paused); return true; } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; }
        }

        private bool ArmWatchdog()
        {
            if (watchdog != null && !watchdog.HasExited) return true;
            using (Process me = Process.GetCurrentProcess())
                try
                {
                    watchdog = Process.Start(new ProcessStartInfo(Program.Self, "--watchdog " + me.Id + " " + me.StartTime.ToFileTimeUtc() + " \"" + Program.LeaseFile + "\"") { UseShellExecute = false, CreateNoWindow = true });
                    return watchdog != null && !watchdog.WaitForExit(150);
                }
                catch (System.ComponentModel.Win32Exception) { return false; }
        }

        /// <summary>For a power cut, or when even the watchdog was ended.</summary>
        public void Recover()
        {
            List<ProcessKey> left = Lease.Read(Program.LeaseFile);
            foreach (ProcessKey k in left) Processes.Resume(k);
            try { File.Delete(Program.LeaseFile); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }

        private static string Names(List<AppItem> list) { return list.Count == 1 ? list[0].Name : Format.Count(list.Count, "app", "apps"); }

        /// <summary>Apps with windows are asked, as by their close button. What has none cannot be asked, and is ended.</summary>
        public async void Close(List<AppItem> apps, bool force)
        {
            apps = apps.Where(CanTouch).ToList();
            if (apps.Count == 0 || Busy != null) return;
            if (Sample) { Items = Items.Except(apps).ToList(); Changed(); return; }
            Work("Closing " + Names(apps));
            List<ProcessKey> keys = apps.SelectMany(i => i.Members).ToList();
            var alive = new HashSet<ProcessKey>();
            Dictionary<int, List<IntPtr>> open = null;
            try
            {
                // A paused one could not answer.
                Wake(apps);
                await Task.Run(() =>
                {
                    // Looked up now: a window number from a minute ago may be another program's.
                    Dictionary<int, List<IntPtr>> seen = Processes.Windows();
                    foreach (AppItem i in apps)
                        if (force || (i.Windows.Count == 0 && !i.Members.Any(k => seen.ContainsKey(k.Pid)))) foreach (ProcessKey k in i.Members) Processes.End(k);
                        else foreach (ProcessKey k in i.Members) if (seen.ContainsKey(k.Pid) && Processes.IsAlive(k)) Processes.AskToClose(seen[k.Pid]);
                    for (int t = 0; t < 25 && keys.Any(Processes.IsAlive); t++) Thread.Sleep(200);
                    alive.UnionWith(keys.Where(Processes.IsAlive));
                    open = Processes.Windows();
                });
            }
            finally { Work(null); }
            List<AppItem> stayed = apps.Where(i => i.Members.Any(alive.Contains)).ToList();
            if (stayed.Count == 0) { Selected.ExceptWith(apps.Select(i => i.Id)); Say("Closed " + Names(apps) + "."); }
            else if (stayed.Any(i => i.Members.Any(k => open.ContainsKey(k.Pid)))) Say(Names(stayed) + (stayed.Count == 1 ? " is still open. It may be asking you something." : " are still open. They may be asking you something."));
            else Say(Names(stayed) + (stayed.Count == 1 ? " closed its window" : " closed their windows") + " and kept running in the background.");
            Refresh();
        }

        public async void FreeMemory()
        {
            if (Busy != null) return;
            if (Sample) { Say("Freed 512 MB from 9 idle processes."); return; }
            if (!keepRead) { Say("The Keep list cannot be read just now, so nothing was touched. Another program is using keep.txt."); return; }
            Work("Freeing memory");
            var keep = new HashSet<string>(Keep, StringComparer.OrdinalIgnoreCase);
            bool deep = Settings.On("deep"), everything = Settings.On("ramCache");
            try
            {
                if (reclaimMeter == null) reclaimMeter = new Meter();
                int caches = 0;
                ulong emptied = 0;
                // First, while whoever pressed the button is still there to answer Windows.
                if (deep || everything) await Task.Run(() =>
                {
                    ulong before = reclaimMeter.Read(new List<Proc>()).Cached;
                    caches = Caches.Ask(Program.Self, deep, everything);
                    ulong after = reclaimMeter.Read(new List<Proc>()).Cached;
                    emptied = before > after ? before - after : 0;
                });
                Reclaim.Outcome o = await Task.Run(() => Reclaim.Run(reclaimMeter, keep));
                Say(Freed(o, deep || everything ? caches : (int?)null, everything ? emptied : (ulong?)null));
            }
            finally { Work(null); }
            Refresh();
        }

        /// <summary>What to say afterwards. caches is null when Windows' caches were not to be cleared.</summary>
        internal static string Freed(Reclaim.Outcome o, int? caches, ulong? emptied = null)
        {
            string much = Format.Bytes((ulong)Math.Max(0, o.Freed));
            string said = o.StoppedOnPaging ? "Stopped early, because Windows began writing memory to disk. Freed " + much + "."
                : o.Freed < 50 * 1048576 ? "There was little sitting idle to give back."
                : "Freed " + much + " from " + Format.Count(o.Asked, "idle process", "idle processes") + ".";
            if (caches == null) return said;
            return said + (caches == Caches.Refused ? " Windows' caches were left alone, because that was not allowed."
                : caches < 0 ? " Windows' caches could not be cleared."
                : emptied != null ? " Emptied " + Format.Bytes(emptied.Value) + " of memory cache."
                : " Windows' caches gave back " + Format.Bytes((ulong)caches.Value * 1048576) + ".");
        }

        public void Work(string what) { Busy = what; Changed(); }

        public void Apply(Finding f, Action<string> open, Action<AppItem> confirmClose)
        {
            // Looked up again: the app may have been closed or pinned since.
            AppItem app = Items.FirstOrDefault(i => i.Id == f.AppId && CanTouch(i));
            if (f.Fix == Fix.FreeMemory) FreeMemory();
            else if (f.Fix == Fix.Strays) open("strays");
            else if (f.Fix == Fix.Disk) open("disk");
            else if (f.Fix == Fix.Pause && app != null) Pause(new[] { app });
            else if (f.Fix == Fix.Close && app != null) confirmClose(app);
        }

        // MARK: Left running

        public async void CheckStrays()
        {
            if (Sample || strayScanning) return;
            strayScanning = true;
            lastStrays = DateTime.UtcNow;
            if (!keepRead) { strayScanning = false; TakeStrays(null); return; }
            var keep = new HashSet<string>(Keep, StringComparer.OrdinalIgnoreCase);
            try { TakeStrays(await Task.Run(() => StrayScan.Find(DateTime.UtcNow, keep))); }
            finally { strayScanning = false; }
        }

        private void TakeStrays(List<Stray> found)
        {
            string before = StraysChecked + "|" + StrayCheckFailed + "|" + string.Join(",", StrayList.Select(s => s.Id.Pid + ":" + s.Id.Start + ":" + s.Bytes / 10485760));
            StraysChecked = true;
            StrayCheckFailed = found == null;
            if (found != null) StrayList = found;
            // A tick only survives if the same process is still there.
            SelectedStrays.IntersectWith(StrayList.Select(s => s.Id));
            Diagnose();
            if (before != StraysChecked + "|" + StrayCheckFailed + "|" + string.Join(",", StrayList.Select(s => s.Id.Pid + ":" + s.Id.Start + ":" + s.Bytes / 10485760))) Changed();
        }

        public async void QuitStrays()
        {
            List<Stray> ticked = StrayList.Where(s => SelectedStrays.Contains(s.Id)).ToList();
            if (ticked.Count == 0 || Busy != null) return;
            if (Sample) { StrayList = StrayList.Except(ticked).ToList(); Changed(); return; }
            Work("Quitting");
            var keep = new HashSet<string>(Keep, StringComparer.OrdinalIgnoreCase);
            int ended = -1;
            List<Stray> after = null;
            try
            {
                await Task.Run(() => { ended = StrayScan.Quit(ticked, DateTime.UtcNow, keep); Thread.Sleep(400); after = StrayScan.Find(DateTime.UtcNow, keep); });
            }
            finally { Work(null); }
            Say(ended < 0 ? "Nothing was quit, because Boost could not check what is in use." : ended == 0 ? "They had already ended, or are in use again." : "Ended " + Format.Count(ended, "process", "processes") + ".");
            TakeStrays(after);
            Refresh();
        }

        // MARK: Report

        /// <summary>For a bug report. App names and sizes and nothing else: no paths, no user name.</summary>
        public string Report()
        {
            var lines = new List<string> {
                "Boost for Windows " + Program.Version + " memory report",
                "Windows " + Environment.OSVersion.Version + ", " + Environment.ProcessorCount + " threads, " + Format.Bytes(Memory.Total), "",
                "Memory " + Math.Round(Memory.Pressure * 100) + "% full, " + Memory.StatusText.ToLowerInvariant(),
                "Cached " + Format.Bytes(Memory.Cached) + ", compressed " + Format.Bytes(Memory.Compressed) + ", page file " + Format.Bytes(Memory.PageFileUsed) + ", Windows " + Memory.KernelParts,
                "Committed " + Format.Bytes(Memory.Commit) + " of " + Format.Bytes(Memory.CommitLimit), "", "Biggest apps",
            };
            lines.AddRange(Items.Where(i => i.Category == Category.App).OrderByDescending(i => i.Bytes).Take(8).Select(i => "  " + i.Name + " " + Format.Bytes(i.Bytes)));
            return string.Join("\r\n", lines);
        }

        /// <summary>What goes along with a word to the maker, shown before it is sent. No app names either: an issue is public.</summary>
        public string Details()
        {
            return "Boost for Windows " + Program.Version + "\nWindows " + Environment.OSVersion.Version + ", " + Environment.ProcessorCount + " threads, " + Format.Whole(Memory.Total) +
                "\nMemory " + Math.Round(Memory.Pressure * 100) + "% full, " + Format.Bytes(Memory.PageFileUsed) + " in the page file\nLook: " + Look.Theme.Name + ", " + (Look.Dark ? "dark" : "light") + ", " + (Look.Matte ? "matte" : "glass") + (Look.Simple ? ", simple" : "");
        }

        // MARK: Start with Windows

        /// <summary>Not a constant, so that a test can point it at a key of its own.</summary>
        public static string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        /// <summary>Where Task Manager and Settings keep what was switched off there. The Run key stays as it is then.</summary>
        public static string ApprovedKey = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run";
        public bool StartsWithWindows
        {
            get
            {
                if (Sample) return false;
                using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(RunKey)) if (k == null || k.GetValue("Boost") == null) return false;
                // An odd first byte means off. No entry means that nobody touched it.
                using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(ApprovedKey))
                {
                    var state = k == null ? null : k.GetValue("Boost") as byte[];
                    return state == null || state.Length == 0 || state[0] % 2 == 0;
                }
            }
            set
            {
                if (Sample) return;
                using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(RunKey))
                    if (value) k.SetValue("Boost", "\"" + Program.Self + "\" --background"); else k.DeleteValue("Boost", false);
                // Switched on here is on, also when it was switched off there before.
                try { using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(ApprovedKey, true)) if (k != null) k.DeleteValue("Boost", false); }
                catch (System.Security.SecurityException) { if (value && !StartsWithWindows) Say("Windows keeps Boost switched off. Switch it on in Task Manager, under Startup."); }
                catch (UnauthorizedAccessException) { if (value && !StartsWithWindows) Say("Windows keeps Boost switched off. Switch it on in Task Manager, under Startup."); }
            }
        }
    }

    /// <summary>One clean: what went, when, and how much it was.</summary>
    public sealed class Cleaned
    {
        public string What;
        public DateTime When;
        public ulong Bytes;
        public bool ToBin;

        public static List<Cleaned> Read(string[] lines)
        {
            var all = new List<Cleaned>();
            foreach (string line in lines ?? new string[0])
            {
                string[] p = line.Split(new[] { '|' }, 4);
                long ticks;
                ulong bytes;
                // Only what a clock can show: a broken line is left out, and does not stop the start.
                if (p.Length == 4 && long.TryParse(p[0], out ticks) && ticks > 0 && ticks <= DateTime.MaxValue.Ticks && ulong.TryParse(p[1], out bytes)) all.Add(new Cleaned { When = new DateTime(ticks, DateTimeKind.Utc), Bytes = bytes, ToBin = p[2] == "bin", What = p[3] });
            }
            return all;
        }
        public override string ToString() { return When.Ticks + "|" + Bytes + "|" + (ToBin ? "bin" : "") + "|" + What.Replace('\r', ' ').Replace('\n', ' '); }
    }

    /// <summary>What the Disk Space screens show, and the only place that removes anything.</summary>
    public sealed class DiskState
    {
        private readonly Engine engine;
        private readonly string home;
        public List<CleanupTarget> Caches = new List<CleanupTarget>();
        public List<DiskItem> Projects = new List<DiskItem>(), Large = new List<DiskItem>(), Models = new List<DiskItem>();
        public List<Installed> Apps = new List<Installed>();
        public readonly HashSet<string> Ticked = new HashSet<string>();
        public bool Scanned, Scanning;
        /// <summary>The last cleans, oldest first.</summary>
        public readonly List<Cleaned> Log = new List<Cleaned>();
        private volatile bool cancel;
        private static string LogFile { get { return Path.Combine(Program.Data, "removed.txt"); } }

        public DiskState(Engine engine, string home) { this.engine = engine; this.home = home; if (!engine.Sample) Log = Cleaned.Read(Settings.Lines(LogFile)); }

        private void Note(string what, ulong bytes, bool toBin)
        {
            if (bytes == 0) return;
            Log.Add(new Cleaned { What = what, When = DateTime.UtcNow, Bytes = bytes, ToBin = toBin });
            if (Log.Count > 100) Log.RemoveRange(0, Log.Count - 100);
            SaveLog();
        }
        private void SaveLog()
        {
            if (engine.Sample) return;
            try { File.WriteAllLines(LogFile, Log.Select(c => c.ToString())); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
        public void Forget() { Log.Clear(); SaveLog(); engine.Settings.Set("removed", "0"); }
        public void DropRoot(string root) { engine.Settings.Set("roots", string.Join("|", ExtraRoots.Where(r => !r.Equals(root, StringComparison.OrdinalIgnoreCase)))); }

        public int IdleDays { get { return engine.Settings.Number("idleDays", 30); } }
        public int LargeMegabytes { get { return engine.Settings.Number("largeMB", 100); } }
        public ulong Removed { get { ulong n; return ulong.TryParse(engine.Settings.Get("removed", "0"), out n) ? n : 0; } }
        public List<string> ExtraRoots { get { return engine.Settings.Get("roots", "").Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries).ToList(); } }
        public ulong CacheBytes { get { return Sum(Caches.Select(c => c.Bytes)); } }
        public ulong SafeBytes { get { return Sum(Caches.Where(c => c.Caution == null).Select(c => c.Bytes)); } }
        public static ulong Sum(IEnumerable<ulong> sizes) { return sizes.Aggregate(0UL, (a, b) => a + b); }

        public bool AddRoot(string folder)
        {
            string real = Boost.Disk.Resolve(folder);
            if (real == null || !ProjectScan.IsAcceptableRoot(real, home)) return false;
            engine.Settings.Set("roots", string.Join("|", ExtraRoots.Concat(new[] { real }).Distinct(StringComparer.OrdinalIgnoreCase)));
            return true;
        }

        // MARK: Other drives

        public List<Drive> Drives = new List<Drive>();
        private bool readingDrives;
        private DateTime drivesRead;
        /// <summary>By their letter. A stick with the same letter counts as the same: a scan only reads, and moving asks first.</summary>
        private List<string> ChosenRoots { get { return engine.Settings.Get("drives", "").Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries).ToList(); } }
        public bool LooksOn(Drive d) { return d.IsMain || ChosenRoots.Contains(d.Root); }
        public void LookOn(Drive d, bool on)
        {
            engine.Settings.Set("drives", string.Join("|", ChosenRoots.Where(r => r != d.Root).Concat(on ? new[] { d.Root } : new string[0])));
            if (Scanned) Scan();
            engine.Touch();
        }
        private List<Drive> Others { get { return Drives.Where(d => !d.IsMain && LooksOn(d)).ToList(); } }
        /// <summary>Of the main drive and the ones chosen beside it.</summary>
        public ulong Total { get { return engine.DiskTotal + Sum(Others.Select(d => d.Total)); } }
        public ulong Free { get { return engine.DiskFree + Sum(Others.Select(d => d.Free)); } }

        /// <summary>Apart from the other readings: a drive that has to wake up, or is failing, takes its time.</summary>
        public async void ReadDrives()
        {
            if (engine.Sample || readingDrives || (DateTime.UtcNow - drivesRead).TotalSeconds < 10) return;
            readingDrives = true;
            try
            {
                string before = string.Join("|", Drives.Select(d => d.Name));
                Drives = await Task.Run(() => Boost.Disk.Drives());
                if (before != string.Join("|", Drives.Select(d => d.Name))) engine.Touch();
            }
            finally { readingDrives = false; drivesRead = DateTime.UtcNow; }
        }

        public void Stop() { cancel = true; }

        public async void Scan()
        {
            if (Scanning || engine.Sample || engine.Busy != null) return;
            Scanning = true;
            cancel = false;
            engine.Touch();
            int days = IdleDays;
            ulong min = (ulong)LargeMegabytes * 1048576;
            List<string> extra = ExtraRoots, chosen = ChosenRoots;
            Func<bool> stop = () => cancel;
            try
            {
                Task<List<CleanupTarget>> caches = Task.Run(() => MeasureCaches(stop));
                Task<List<DiskItem>> projects = Task.Run(() =>
                {
                    List<string> there = chosen.SelectMany(WholeDrive.Folders).ToList();
                    return ProjectScan.Scan(ProjectRoots(extra.Concat(there)), days, DateTime.UtcNow, stop, there);
                });
                Task<List<DiskItem>> large = Task.Run(() => LargeFileScan.Scan(LargeRoots(chosen), min, DateTime.UtcNow, stop, chosen));
                Task<List<DiskItem>> models = Task.Run(() => ModelScan.Scan(home, DateTime.UtcNow, stop));
                Task<List<Installed>> apps = Task.Run(() => Installed.All());
                await Task.WhenAll(caches, projects, large, models, apps);
                // Half a scan would show half sizes as if they were whole.
                if (cancel) { engine.Say("Scan stopped."); return; }
                Caches = caches.Result; Projects = projects.Result; Large = large.Result; Models = models.Result; Apps = apps.Result;
                Ticked.Clear();
                Scanned = true;
            }
            finally { Scanning = false; engine.Touch(); }
            engine.DiskChanged();
        }

        private List<CleanupTarget> MeasureCaches(Func<bool> stop)
        {
            List<CleanupTarget> all = DiskScan.Targets(home);
            List<KeyValuePair<string, string>> running = Boost.Disk.Running();
            Parallel.ForEach(all, new ParallelOptions { MaxDegreeOfParallelism = 4 }, t => { if (t.IsBin) t.Bytes = Boost.Disk.BinBytes(); else DiskScan.Measure(t, running, DateTime.UtcNow, stop); });
            return all.Where(t => t.Bytes > 0 || t.HeldBytes >= 10000000).ToList();
        }

        private List<string> ProjectRoots(IEnumerable<string> extra)
        {
            List<string> roots = ProjectScan.Roots(home).Concat(extra.Where(r => Directory.Exists(r) && ProjectScan.IsAcceptableRoot(r, home))).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            return roots.Where(r => !roots.Any(o => Files.IsInside(r, o))).ToList();
        }

        /// <summary>Asked of Windows, because OneDrive moves Desktop, Documents and Pictures into its own folder.</summary>
        private List<string> LargeRoots(List<string> chosen)
        {
            var roots = new List<string> { Path.Combine(home, "Downloads") };
            foreach (var f in new[] { Environment.SpecialFolder.DesktopDirectory, Environment.SpecialFolder.MyDocuments, Environment.SpecialFolder.MyMusic, Environment.SpecialFolder.MyPictures, Environment.SpecialFolder.MyVideos })
                roots.Add(Environment.GetFolderPath(f));
            // One moved into another person's folder is not read, and one on another drive only if that drive was chosen.
            return roots.Where(r => r.Length > 0 && (Files.IsInside(r, home) || chosen.Any(d => Files.IsInside(r, d)))).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }

        public async void Clean(List<CleanupTarget> rows)
        {
            if (rows.Count == 0 || engine.Busy != null || engine.Sample) return;
            engine.Work("Cleaning");
            ulong freed = 0;
            int skipped = 0;
            var gone = new List<KeyValuePair<string, ulong>>();
            Interlocked.Exchange(ref cleaned, 0);
            try
            {
                await Task.Run(() =>
                {
                    // Read again now: something may have been started since the scan.
                    List<KeyValuePair<string, string>> running = Boost.Disk.Running();
                    foreach (CleanupTarget t in rows)
                    {
                        if (t.IsBin) { ulong before = Boost.Disk.BinBytes(); if (Boost.Disk.EmptyBin()) { freed += before; gone.Add(new KeyValuePair<string, ulong>(t.Name, before)); } continue; }
                        CleanResult r = DiskScan.Clean(t, home, running, DateTime.UtcNow, Boost.Disk.Resolve, n => Interlocked.Add(ref cleaned, (long)n));
                        freed += r.Bytes;
                        gone.Add(new KeyValuePair<string, ulong>(t.Name, r.Bytes));
                        skipped += r.Skipped + r.Refused;
                    }
                });
            }
            finally { engine.Work(null); }
            Count(freed);
            foreach (var g in gone) Note(g.Key, g.Value, false);
            engine.Say("Freed " + Format.Bytes(freed) + "." + (skipped > 0 ? " " + Format.Count(skipped, "item is", "items are") + " in use and stayed." : ""));
            // Only what was cleaned has changed. Reading everything again took longer than the cleaning.
            // Until then, or when that is stopped, no old sizes.
            Caches = Caches.Where(c => !rows.Contains(c)).ToList();
            Ticked.Clear();
            Scanning = true;
            cancel = false;
            engine.Touch();
            try
            {
                List<CleanupTarget> now = await Task.Run(() => MeasureCaches(() => cancel));
                if (!cancel) Caches = now;
            }
            finally { Scanning = false; engine.Touch(); }
            engine.DiskChanged();
        }
        private long cleaned;
        /// <summary>What to say while it cleans, or null.</summary>
        public string Progress { get { return engine.Busy != "Cleaning" ? null : "Cleaning, " + Format.Bytes((ulong)Interlocked.Read(ref cleaned)) + " so far. Many small files take a while."; } }

        public async void Recycle(List<DiskItem> items)
        {
            if (items.Count == 0 || engine.Busy != null || engine.Sample) return;
            engine.Work("Moving to the Recycle Bin");
            int days = IdleDays, moved = 0;
            ulong bytes = 0;
            var refused = new List<string>();
            var gone = new HashSet<string>();
            try
            {
                await Task.Run(() =>
                {
                    foreach (DiskItem i in items)
                    {
                        DateTime now = DateTime.UtcNow;
                        string why = Models.Contains(i) ? ModelScan.Verify(i, home, now, Boost.Disk.Resolve)
                            : i.Kind == "file" ? LargeFileScan.Verify(i, now, Boost.Disk.Resolve) : ProjectScan.Verify(i, days, now, Boost.Disk.Resolve);
                        if (why == null && !i.Parts.All(Boost.Disk.HasBin)) why = "its drive has no Recycle Bin, so delete it in File Explorer if you are sure";
                        if (why == null && !Boost.Disk.Recycle(i.Parts)) why = "in use, or not moved";
                        if (why != null) { refused.Add(i.Name + ": " + why); continue; }
                        moved++;
                        bytes += i.Bytes;
                        gone.Add(i.Path);
                    }
                });
            }
            finally { engine.Work(null); }
            // Not counted as removed yet. That happens when the bin is emptied.
            foreach (List<DiskItem> list in new[] { Projects, Large, Models }) list.RemoveAll(i => gone.Contains(i.Path));
            Ticked.ExceptWith(gone);
            if (moved > 0) Note(items.First(i => gone.Contains(i.Path)).Name + (moved > 1 ? " and " + (moved - 1) + " more" : ""), bytes, true);
            engine.Say((moved > 0 ? "Moved " + Format.Count(moved, "item", "items") + ", " + Format.Bytes(bytes) + ". Empty the Recycle Bin to get the space back. " : "") + (refused.Count > 0 ? "Not moved: " + string.Join("; ", refused.Take(2)) + "." : ""));
            engine.Touch();
            engine.DiskChanged();
        }

        private void Count(ulong bytes) { engine.Settings.Set("removed", (Removed + bytes).ToString()); }

        public void Uninstall(Installed app)
        {
            if (engine.Sample) return;
            string[] command = Installed.Parse(app.Command, File.Exists);
            try
            {
                // Its own uninstaller, or Windows' list of apps where that cannot be told for certain.
                if (command == null) Process.Start("ms-settings:appsfeatures");
                else Process.Start(new ProcessStartInfo(command[0], command[1]) { UseShellExecute = true });
            }
            catch (System.ComponentModel.Win32Exception) { engine.Say("The uninstaller was not started."); }
        }
    }

    /// <summary>The icons of programs, kept once each.</summary>
    public static class AppIcons
    {
        private static readonly Dictionary<string, ImageSource> Known = new Dictionary<string, ImageSource>(StringComparer.OrdinalIgnoreCase);
        public static ImageSource For(string path)
        {
            ImageSource image;
            if (string.IsNullOrEmpty(path)) return null;
            if (Known.TryGetValue(path, out image)) return image;
            try
            {
                using (System.Drawing.Icon icon = System.Drawing.Icon.ExtractAssociatedIcon(path))
                    if (icon != null) { image = Imaging.CreateBitmapSourceFromHIcon(icon.Handle, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); image.Freeze(); }
            }
            catch (IOException) { }
            catch (ArgumentException) { }
            catch (UnauthorizedAccessException) { }
            catch (System.ComponentModel.Win32Exception) { }
            return Known[path] = image;
        }
        public static ImageSource Boost { get { return Own("icon.png"); } }
        /// <summary>The mark alone, for the head of the side.</summary>
        public static ImageSource Mark { get { return Own("mark.png"); } }
        /// <summary>What a screen of Boost Pro looks like, or null when there is no picture of it.</summary>
        public static ImageSource Example(string id) { return Own(id + "-dark.jpg"); }
        private static ImageSource Own(string file)
        {
            {
                ImageSource image;
                if (Known.TryGetValue("*" + file, out image)) return image;
                var logo = new BitmapImage();
                using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream(file))
                {
                    if (s == null) return Known["*" + file] = null;
                    logo.BeginInit();
                    logo.CacheOption = BitmapCacheOption.OnLoad;
                    logo.StreamSource = s;
                    logo.EndInit();
                }
                // Frozen, or only the thread that read it may use it.
                logo.Freeze();
                return Known["*" + file] = logo;
            }
        }
    }
}
