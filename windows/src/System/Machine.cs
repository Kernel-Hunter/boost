using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Boost
{
    /// <summary>One process, as read from the system in a single call.</summary>
    public sealed class Proc
    {
        public int Pid, Ppid;
        public string Name = "", Path = "";
        public long Start, Cpu;             // FILETIME units
        public ulong Private, WorkingSet;
        public bool Suspended, Mine;
        public ProcessKey Key { get { return new ProcessKey(Pid, Start); } }
    }

    /// <summary>The process table and what may be asked of a process.</summary>
    public static class Processes
    {
        private sealed class Known { public string Path; public bool Mine; }
        // Keyed on the start time as well: a pid alone would hand a new process
        // the path of the dead one that had its number.
        private static readonly Dictionary<ProcessKey, Known> Cache = new Dictionary<ProcessKey, Known>();
        private static readonly SecurityIdentifier Me = WindowsIdentity.GetCurrent().User;

        /// <summary>
        /// One call for everything, and not Process.GetProcesses(): that opens each
        /// process in turn, is refused by many, and cannot say who the parent is.
        /// </summary>
        public static List<Proc> Snapshot()
        {
            int size = 1 << 20, needed;
            IntPtr buffer = Marshal.AllocHGlobal(size);
            try
            {
                int status;
                while ((status = Native.NtQuerySystemInformation(5, buffer, size, out needed)) == unchecked((int)0xC0000004))
                {
                    Marshal.FreeHGlobal(buffer);
                    buffer = IntPtr.Zero;
                    size = Math.Max(size * 2, needed + 65536);
                    buffer = Marshal.AllocHGlobal(size);
                }
                var found = new List<Proc>();
                if (status != 0) return found;
                for (IntPtr at = buffer; ; at = IntPtr.Add(at, Marshal.ReadInt32(at)))
                {
                    var p = new Proc
                    {
                        Private = (ulong)Marshal.ReadInt64(at, 0x08), Start = Marshal.ReadInt64(at, 0x20),
                        Cpu = Marshal.ReadInt64(at, 0x28) + Marshal.ReadInt64(at, 0x30),
                        Pid = (int)Marshal.ReadInt64(at, 0x50), Ppid = (int)Marshal.ReadInt64(at, 0x58), WorkingSet = (ulong)Marshal.ReadInt64(at, 0x90),
                    };
                    int length = Marshal.ReadInt16(at, 0x38);
                    IntPtr name = Marshal.ReadIntPtr(at, 0x40);
                    if (name != IntPtr.Zero && length > 0) p.Name = Marshal.PtrToStringUni(name, length / 2);
                    int threads = Marshal.ReadInt32(at, 4);
                    p.Suspended = threads > 0;
                    // Waiting (5) because it was suspended (5), on every thread.
                    for (int i = 0; i < threads && p.Suspended; i++)
                        p.Suspended = Marshal.ReadInt32(at, 0x100 + i * 0x50 + 0x44) == 5 && Marshal.ReadInt32(at, 0x100 + i * 0x50 + 0x48) == 5;
                    if (p.Pid > 4) found.Add(p);
                    if (Marshal.ReadInt32(at) == 0) break;
                }
                Describe(found);
                return found;
            }
            finally { if (buffer != IntPtr.Zero) Marshal.FreeHGlobal(buffer); }
        }

        private static void Describe(List<Proc> found)
        {
            long recent = DateTime.UtcNow.AddSeconds(-15).ToFileTimeUtc();
            lock (Cache)
            {
                foreach (Proc p in found)
                {
                    Known k;
                    if (!Cache.TryGetValue(p.Key, out k))
                    {
                        k = Look(p.Pid);
                        // One that is only just starting may not have its path yet. Ask again next time.
                        if (k.Path.Length > 0 || p.Start < recent) Cache[p.Key] = k;
                    }
                    p.Path = k.Path;
                    p.Mine = k.Mine;
                }
                if (Cache.Count <= found.Count * 2) return;
                var live = new HashSet<ProcessKey>(found.Select(p => p.Key));
                foreach (ProcessKey gone in Cache.Keys.Where(k => !live.Contains(k)).ToList()) Cache.Remove(gone);
            }
        }

        private static Known Look(int pid)
        {
            var k = new Known { Path = "" };
            IntPtr h = Native.OpenProcess(Native.QueryLimited, false, pid);
            if (h == IntPtr.Zero) return k;
            try
            {
                int size = 2048;
                var name = new StringBuilder(size);
                if (Native.QueryFullProcessImageName(h, 0, name, ref size)) k.Path = name.ToString();
                IntPtr token;
                if (Native.OpenProcessToken(h, 8, out token))
                {
                    try { using (var who = new WindowsIdentity(token)) k.Mine = who.User == Me; }
                    catch (ArgumentException) { }
                    catch (System.Security.SecurityException) { }
                    finally { Native.CloseHandle(token); }
                }
            }
            finally { Native.CloseHandle(h); }
            return k;
        }

        /// <summary>
        /// Windows leaves a dead parent's number in place and gives that number to
        /// someone new. A parent younger than its child is a stranger.
        /// </summary>
        public static bool IsOrphan(Proc p, Dictionary<int, Proc> byPid)
        {
            Proc parent;
            return !byPid.TryGetValue(p.Ppid, out parent) || parent.Start > p.Start;
        }

        public static string CommandLine(int pid)
        {
            IntPtr h = Native.OpenProcess(Native.QueryLimited, false, pid);
            if (h == IntPtr.Zero) return "";
            IntPtr buffer = IntPtr.Zero;
            try
            {
                int needed;
                Native.NtQueryInformationProcess(h, 60, IntPtr.Zero, 0, out needed);
                if (needed <= 0 || needed > 1 << 20) return "";
                buffer = Marshal.AllocHGlobal(needed);
                if (Native.NtQueryInformationProcess(h, 60, buffer, needed, out needed) != 0) return "";
                int length = (ushort)Marshal.ReadInt16(buffer);
                return length == 0 ? "" : Marshal.PtrToStringUni(Marshal.ReadIntPtr(buffer, 8), length / 2);
            }
            finally { if (buffer != IntPtr.Zero) Marshal.FreeHGlobal(buffer); Native.CloseHandle(h); }
        }

        public static string[] SplitArguments(string line)
        {
            // Given nothing, Windows answers with the caller's own path.
            if (string.IsNullOrWhiteSpace(line)) return new string[0];
            int count;
            IntPtr list = Native.CommandLineToArgvW(line, out count);
            if (list == IntPtr.Zero) return new string[0];
            try { return Enumerable.Range(0, count).Select(i => Marshal.PtrToStringUni(Marshal.ReadIntPtr(list, i * IntPtr.Size))).ToArray(); }
            finally { Native.LocalFree(list); }
        }

        /// <summary>The folder it was started in, or null. Read from the process itself, since Windows has no call for it.</summary>
        public static string Folder(int pid)
        {
            IntPtr h = Native.OpenProcess(Native.QueryInfo | Native.VmRead, false, pid), info = IntPtr.Zero;
            if (h == IntPtr.Zero) return null;
            try
            {
                info = Marshal.AllocHGlobal(48);
                int needed;
                if (Native.NtQueryInformationProcess(h, 0, info, 48, out needed) != 0) return null;
                byte[] pointer = Read(h, IntPtr.Add(Marshal.ReadIntPtr(info, 8), 0x20), 8);
                if (pointer == null) return null;
                byte[] path = Read(h, new IntPtr(BitConverter.ToInt64(pointer, 0) + 0x38), 16);
                if (path == null) return null;
                int length = BitConverter.ToUInt16(path, 0);
                byte[] text = length == 0 ? null : Read(h, new IntPtr(BitConverter.ToInt64(path, 8)), length);
                return text == null ? null : Encoding.Unicode.GetString(text).TrimEnd('\\');
            }
            finally { if (info != IntPtr.Zero) Marshal.FreeHGlobal(info); Native.CloseHandle(h); }
        }

        private static byte[] Read(IntPtr process, IntPtr address, int size)
        {
            var buffer = new byte[size];
            IntPtr read;
            return Native.ReadProcessMemory(process, address, buffer, new IntPtr(size), out read) && read.ToInt64() == size ? buffer : null;
        }

        // MARK: Acting on a process

        /// <summary>
        /// Everything that changes a process goes through here. The start time is read
        /// from the opened handle, and while a handle is open Windows cannot give the
        /// number away, so there is no moment in which this could hit a stranger.
        /// </summary>
        private static bool With(ProcessKey key, uint access, Func<IntPtr, bool> act)
        {
            if (key.Pid <= 4 || key.Pid == Process.GetCurrentProcess().Id) return false;
            IntPtr h = Native.OpenProcess(access | Native.QueryLimited | Native.Synchronize, false, key.Pid);
            if (h == IntPtr.Zero) return false;
            try
            {
                long start, exited, kernel, user;
                if (!Native.GetProcessTimes(h, out start, out exited, out kernel, out user) || start != key.Start) return false;
                // Open handles keep a dead process findable, so ask if it is alive.
                if (Native.WaitForSingleObject(h, 0) == 0) return false;
                int size = 2048;
                var name = new StringBuilder(size);
                if (!Native.QueryFullProcessImageName(h, 0, name, ref size) || Guard.IsProtected(name.ToString())) return false;
                return act(h);
            }
            finally { Native.CloseHandle(h); }
        }

        public static bool IsAlive(ProcessKey key) { return With(key, 0, h => true); }
        public static bool Suspend(ProcessKey key) { return With(key, Native.SuspendResume, h => Native.NtSuspendProcess(h) == 0); }
        public static bool Resume(ProcessKey key) { return With(key, Native.SuspendResume, h => Native.NtResumeProcess(h) == 0); }
        public static bool End(ProcessKey key) { return With(key, Native.Terminate, h => Native.TerminateProcess(h, 1)); }
        public static bool Trim(ProcessKey key) { return With(key, Native.SetQuota | Native.QueryInfo, h => Native.K32EmptyWorkingSet(h)); }

        // MARK: Windows on screen

        /// <summary>Which processes have a window somebody can see, and those windows.</summary>
        public static Dictionary<int, List<IntPtr>> Windows()
        {
            var found = new Dictionary<int, List<IntPtr>>();
            Native.EnumWindows((window, _) =>
            {
                if (!Native.IsWindowVisible(window) || Native.GetWindowTextLength(window) == 0) return true;
                int hidden, pid;
                // Cloaked is how Windows hides what is on another virtual desktop, and an
                // app there is as open, and its work as unsaved, as one on this desktop.
                bool cloaked = Native.DwmGetWindowAttribute(window, 14, out hidden, 4) == 0 && hidden != 0;
                string kind = ClassOf(window);
                if (cloaked && kind == "Windows.UI.Core.CoreWindow") return true;
                if ((Native.GetWindowLongPtr(window, -20).ToInt64() & 0x80) != 0) return true;
                Native.GetWindowThreadProcessId(window, out pid);
                if (kind == "ApplicationFrameWindow")
                {
                    // The frame of a Store app belongs to Windows; the app is inside it.
                    int frame = pid;
                    Native.EnumChildWindows(window, (child, __) =>
                    {
                        int inner;
                        Native.GetWindowThreadProcessId(child, out inner);
                        if (inner == frame) return true;
                        pid = inner;
                        return false;
                    }, IntPtr.Zero);
                    // What a Store app that was put to sleep leaves behind: a frame with nothing in it.
                    if (cloaked && pid == frame) return true;
                }
                List<IntPtr> list;
                if (!found.TryGetValue(pid, out list)) found[pid] = list = new List<IntPtr>();
                list.Add(window);
                return true;
            }, IntPtr.Zero);
            return found;
        }

        /// <summary>
        /// Whose window lies on top, not counting this program's own: to press its button
        /// somebody has just put Boost in front of what they are really working in.
        /// </summary>
        public static int InFront(Dictionary<int, List<IntPtr>> windows, int self)
        {
            int front = 0;
            Native.EnumWindows((window, _) =>       // from the top down
            {
                if (Native.IsIconic(window)) return true;
                front = windows.FirstOrDefault(w => w.Key != self && w.Value.Contains(window)).Key;
                return front == 0;
            }, IntPtr.Zero);
            return front;
        }

        private static string ClassOf(IntPtr window)
        {
            var name = new StringBuilder(256);
            Native.GetClassName(window, name, 256);
            return name.ToString();
        }

        /// <summary>The same as clicking its close button, so it can still ask to save.</summary>
        public static void AskToClose(IEnumerable<IntPtr> windows)
        {
            foreach (IntPtr w in windows) Native.PostMessage(w, 0x10, IntPtr.Zero, IntPtr.Zero);
        }

        // MARK: Services

        /// <summary>Pids of running services, or null when they cannot be listed, and then nothing may be called a stray.</summary>
        public static HashSet<int> Services()
        {
            IntPtr manager = Native.OpenSCManager(null, null, 4), buffer = IntPtr.Zero;
            if (manager == IntPtr.Zero) return null;
            try
            {
                int needed, count, resume = 0;
                Native.EnumServicesStatusEx(manager, 0, 0x30, 1, IntPtr.Zero, 0, out needed, out count, ref resume, null);
                int size = needed + 16384;
                buffer = Marshal.AllocHGlobal(size);
                resume = 0;
                if (!Native.EnumServicesStatusEx(manager, 0, 0x30, 1, buffer, size, out needed, out count, ref resume, null) || count == 0) return null;
                return new HashSet<int>(Enumerable.Range(0, count).Select(i => Marshal.ReadInt32(buffer, i * 56 + 44)));
            }
            finally { if (buffer != IntPtr.Zero) Marshal.FreeHGlobal(buffer); Native.CloseServiceHandle(manager); }
        }
    }

    /// <summary>Finds leftovers. Every step that fails makes the answer "cannot tell", never "nothing there" and never a guess.</summary>
    public static class StrayScan
    {
        public const string ProbeArgument = "--console-probe";

        /// <summary>
        /// Says which processes have a console somebody can still see. Asking means
        /// joining that console for a moment, and closing it then would close whoever
        /// joined. So a throwaway copy of this program does it, not Boost itself.
        /// </summary>
        public static int Probe(string[] args)
        {
            var output = Console.Out;
            Native.SetConsoleCtrlHandler(IntPtr.Zero, true);
            Native.FreeConsole();
            foreach (string arg in args)
            {
                int pid;
                if (!int.TryParse(arg, out pid)) continue;
                bool seen;
                if (Native.AttachConsole(pid))
                {
                    IntPtr window = Native.GetConsoleWindow();
                    var name = new StringBuilder(64);
                    if (window != IntPtr.Zero) Native.GetClassName(window, name, 64);
                    // Windows Terminal and VS Code draw the console themselves. Theirs
                    // has a hidden stand-in window, and it dies with the tab.
                    seen = window != IntPtr.Zero && (Native.IsWindowVisible(window) || name.ToString() == "PseudoConsoleWindow");
                    Native.FreeConsole();
                }
                else
                {
                    int error = Marshal.GetLastWin32Error();
                    // 6: it has no console. 87 and 31: it has gone. Anything else is a
                    // refusal, and then it counts as in use.
                    seen = error != 6 && error != 87 && error != 31;
                }
                output.WriteLine(pid + " " + (seen ? 1 : 0));
            }
            output.Flush();
            return 0;
        }

        private static Dictionary<int, bool> Consoles(IList<int> pids)
        {
            var answer = new Dictionary<int, bool>();
            if (pids.Count == 0) return answer;
            var start = new ProcessStartInfo(System.Reflection.Assembly.GetEntryAssembly().Location, ProbeArgument + " " + string.Join(" ", pids))
            { UseShellExecute = false, RedirectStandardOutput = true, CreateNoWindow = true };
            using (Process p = Process.Start(start))
            {
                var lines = p.StandardOutput.ReadToEndAsync();
                // A console whose host is frozen never answers.
                if (!lines.Wait(8000)) { try { p.Kill(); } catch (InvalidOperationException) { } return null; }
                foreach (string line in lines.Result.Split('\n'))
                {
                    string[] parts = line.Trim().Split(' ');
                    int pid;
                    if (parts.Length == 2 && int.TryParse(parts[0], out pid)) answer[pid] = parts[1] == "1";
                }
            }
            return pids.All(answer.ContainsKey) ? answer : null;
        }

        /// <summary>Null when it cannot tell.</summary>
        public static List<Stray> Find(DateTime now, HashSet<string> keep)
        {
            List<Proc> all = Processes.Snapshot();
            HashSet<int> services = Processes.Services();
            if (services == null || all.Count == 0) return null;
            Dictionary<int, List<IntPtr>> windows = Processes.Windows();
            Dictionary<int, Proc> byPid = all.ToDictionary(p => p.Pid);
            var children = new Dictionary<int, List<int>>();
            var orphans = new HashSet<int>();
            foreach (Proc p in all)
            {
                if (Processes.IsOrphan(p, byPid)) { orphans.Add(p.Pid); continue; }
                List<int> kids;
                if (!children.TryGetValue(p.Ppid, out kids)) children[p.Ppid] = kids = new List<int>();
                kids.Add(p.Pid);
            }
            // Command lines are read only for what could qualify: my orphans and what they started.
            var wanted = new HashSet<int>();
            foreach (Proc p in all.Where(p => p.Mine && orphans.Contains(p.Pid) && !services.Contains(p.Pid) && !Guard.IsProtected(p.Path)
                && (!Guard.IsSystemPath(p.Path) || Strays.Program(p.Path) == "cmd")))
            {
                wanted.Add(p.Pid);
                wanted.UnionWith(Strays.Descendants(p.Pid, children, null));
            }
            var procs = wanted.Select(pid => byPid[pid]).Select(p => new StrayProcess
            {
                Pid = p.Pid, Ppid = p.Ppid, Orphan = orphans.Contains(p.Pid), Mine = p.Mine, Start = p.Start, Path = p.Path,
                Args = Processes.SplitArguments(Processes.CommandLine(p.Pid)), HasWindow = windows.ContainsKey(p.Pid), Service = services.Contains(p.Pid),
            }).ToList();
            Dictionary<int, ulong> memory = all.ToDictionary(p => p.Pid, p => p.Private);

            // First without asking about consoles, which leaves a handful, then again
            // with the answers for those trees.
            List<Stray> maybe = Strays.Build(procs, memory, now, keep);
            if (maybe.Count == 0) return maybe;
            var trees = new HashSet<int>(maybe.SelectMany(s => new[] { s.Id.Pid }.Concat(Strays.Descendants(s.Id.Pid, children, null))));
            Dictionary<int, bool> consoles = Consoles(trees.ToList());
            if (consoles == null) return null;
            foreach (StrayProcess p in procs.Where(p => trees.Contains(p.Pid)))
            {
                p.HasTerminal = consoles[p.Pid];
                p.Folder = Processes.Folder(p.Pid);
            }
            return Strays.Build(procs, memory, now, keep);
        }

        /// <summary>
        /// Ends the ticked ones, after looking again: the list on screen may be minutes
        /// old. Only what was listed when it was ticked, each checked against the start
        /// time it had then. Returns how many processes ended, or -1 if it cannot tell.
        /// </summary>
        public static int Quit(IList<Stray> ticked, DateTime now, HashSet<string> keep)
        {
            List<Stray> fresh = Find(now, keep);
            if (fresh == null) return -1;
            int ended = 0;
            foreach (Stray old in ticked)
            {
                Stray still = fresh.FirstOrDefault(s => s.Id.Equals(old.Id));
                if (still == null) continue;
                // Parent first, so it cannot start a replacement for a child that ended.
                foreach (ProcessKey member in old.Members.Where(still.Members.Contains)) if (Processes.End(member)) ended++;
            }
            return ended;
        }
    }

    /// <summary>Memory, processor and graphics readings.</summary>
    public sealed class Meter
    {
        private readonly IntPtr low = Native.CreateMemoryResourceNotification(0);
        private readonly IntPtr query;
        private readonly Dictionary<string, IntPtr> counters = new Dictionary<string, IntPtr>();
        private long idle, busy;

        public double Processor { get; private set; }
        /// <summary>Null where Windows does not count it, as in most virtual machines.</summary>
        public double? Graphics { get; private set; }

        public Meter()
        {
            if (Native.PdhOpenQuery(null, IntPtr.Zero, out query) != 0) return;
            // The English names, because the counters are called something else on a German or Arabic Windows.
            foreach (string name in new[] { "Standby Cache Normal Priority Bytes", "Standby Cache Reserve Bytes", "Standby Cache Core Bytes", "Modified Page List Bytes",
                "Free & Zero Page List Bytes", "Pool Paged Resident Bytes", "System Driver Resident Bytes" }) Add(name, "\\Memory\\" + name);
            Add("gpu", "\\GPU Engine(*)\\Utilization Percentage");
        }

        private void Add(string name, string path)
        {
            IntPtr counter;
            if (Native.PdhAddEnglishCounter(query, path, IntPtr.Zero, out counter) == 0) counters[name] = counter;
        }

        private ulong Value(string name)
        {
            IntPtr counter;
            Native.CounterValue v;
            return counters.TryGetValue(name, out counter) && Native.PdhGetFormattedCounterValue(counter, 0x400, IntPtr.Zero, out v) == 0 && v.Large > 0 ? (ulong)v.Large : 0;
        }

        public MemoryStats Read(List<Proc> all)
        {
            var m = new MemoryStats();
            ulong paged = 0, fixedPool = 0;
            Native.PerformanceInformation info;
            if (Native.K32GetPerformanceInfo(out info, Marshal.SizeOf(typeof(Native.PerformanceInformation))))
            {
                ulong page = info.PageSize.ToUInt64();
                m.Total = info.PhysicalTotal.ToUInt64() * page;
                m.Available = info.PhysicalAvailable.ToUInt64() * page;
                m.Commit = info.CommitTotal.ToUInt64() * page;
                m.CommitLimit = info.CommitLimit.ToUInt64() * page;
                m.PageFileUsed = PageFile() * page;
                paged = info.KernelPaged.ToUInt64() * page;
                fixedPool = info.KernelNonpaged.ToUInt64() * page;
            }
            bool signal;
            m.LowSignal = Native.QueryMemoryResourceNotification(low, out signal) && signal;
            if (query != IntPtr.Zero) Native.PdhCollectQueryData(query);
            Func<string, ulong> value = name => MemoryStats.Counted(Value(name), m.Total);
            m.Modified = value("Modified Page List Bytes");
            m.Cached = value("Standby Cache Normal Priority Bytes") + value("Standby Cache Reserve Bytes") + value("Standby Cache Core Bytes") + m.Modified;
            m.Free = value("Free & Zero Page List Bytes");
            foreach (Proc p in all) if (p.Name == "Memory Compression") m.Compressed += p.WorkingSet; else m.App += p.Private;
            ulong resident = Value("Pool Paged Resident Bytes"), drivers = Value("System Driver Resident Bytes");
            m.Kernel = MemoryStats.Holds(m.Used > m.Compressed ? m.Used - m.Compressed : 0, fixedPool,
                // The part of the paged pool that is in memory cannot be larger than all of it.
                MemoryStats.Counted(resident, paged), MemoryStats.Counted(drivers, m.Total));
            m.KernelParts = Format.Bytes(fixedPool) + " fixed, " + Format.Bytes(resident) + " of " + Format.Bytes(paged) + " paged, " + Format.Bytes(drivers) + " drivers";
            m.Impossible = m.Odd(fixedPool + resident + drivers);
            Graphics = Engines();

            long nowIdle, kernel, user;
            if (Native.GetSystemTimes(out nowIdle, out kernel, out user))
            {
                long nowBusy = kernel + user;       // kernel time includes idle time
                if (busy != 0 && nowBusy > busy) Processor = Math.Max(0, Math.Min(1, 1 - (double)(nowIdle - idle) / (nowBusy - busy)));
                idle = nowIdle;
                busy = nowBusy;
            }
            return m;
        }

        private static ulong PageFile()
        {
            IntPtr buffer = Marshal.AllocHGlobal(4096);
            try
            {
                int needed;
                if (Native.NtQuerySystemInformation(18, buffer, 4096, out needed) != 0 || needed == 0) return 0;
                ulong used = 0;
                for (IntPtr at = buffer; ; at = IntPtr.Add(at, Marshal.ReadInt32(at)))
                {
                    used += (uint)Marshal.ReadInt32(at, 8);
                    if (Marshal.ReadInt32(at) == 0) return used;
                }
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }

        /// <summary>The busiest engine, as Task Manager shows it: one engine's share is the sum over every process using it.</summary>
        private double? Engines()
        {
            IntPtr counter;
            if (!counters.TryGetValue("gpu", out counter)) return null;
            int size = 0, count;
            Native.PdhGetFormattedCounterArray(counter, 0x200, ref size, out count, IntPtr.Zero);
            if (size <= 0) return Graphics;
            IntPtr buffer = Marshal.AllocHGlobal(size);
            try
            {
                if (Native.PdhGetFormattedCounterArray(counter, 0x200, ref size, out count, buffer) != 0) return Graphics;
                var engines = new Dictionary<string, double>();
                for (int i = 0; i < count; i++)
                {
                    IntPtr at = IntPtr.Add(buffer, i * 24);
                    if (Marshal.ReadInt32(at, 8) > 1) continue;     // not valid or new data
                    string name = Marshal.PtrToStringUni(Marshal.ReadIntPtr(at));
                    int cut = name.IndexOf("_luid", StringComparison.Ordinal);      // "pid_123_luid_..._eng_0_engtype_3D"
                    string engine = cut < 0 ? name : name.Substring(cut);
                    double sum;
                    engines.TryGetValue(engine, out sum);
                    engines[engine] = sum + BitConverter.Int64BitsToDouble(Marshal.ReadInt64(at, 16));
                }
                return engines.Count == 0 ? 0 : Math.Min(1, engines.Values.Max() / 100);
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }
    }

    /// <summary>
    /// Gives memory back without closing anything.
    ///
    /// The well-known tools call EmptyWorkingSet on every process at once. The number
    /// drops, everything is then read back, and the PC is slower for it. This asks only
    /// apps that sat idle while it watched, never the one in front and never a kept one.
    /// It goes one at a time and waits for Windows to squeeze what came back, because all
    /// at once is more than it can squeeze and the rest goes to the disk. And it stops as
    /// soon as the page file grows: paging is the failure, not a price worth paying for a
    /// nicer number.
    /// </summary>
    public static class Reclaim
    {
        public sealed class Outcome { public long Freed; public int Asked; public bool StoppedOnPaging; }
        public const ulong PagingLimit = 32 * 1048576;
        private const ulong Worthwhile = 20 * 1048576, Backlog = 64 * 1048576;
        /// <summary>Milliseconds to wait for Windows, all in all.</summary>
        private const int Patience = 15000;

        /// <summary>Pure, so the rule can be tested: who was idle between two readings, and may be asked.</summary>
        public static List<Proc> Idle(List<Proc> before, List<Proc> after, HashSet<ProcessKey> leave)
        {
            Dictionary<ProcessKey, long> cpu = before.ToDictionary(p => p.Key, p => p.Cpu);
            return after.Where(p => p.Mine && !p.Suspended && p.Private >= Worthwhile && p.Path.Length > 0 && !Guard.IsProtected(p.Path) && !Guard.IsSystemPath(p.Path)
                && !leave.Contains(p.Key) && cpu.ContainsKey(p.Key) && p.Cpu - cpu[p.Key] <= 160000)   // 16 ms, one tick
                .OrderByDescending(p => p.Private).ToList();
        }

        /// <summary>The app in front and the ones on the Keep list, each with all its helpers, whatever those are called.</summary>
        public static HashSet<ProcessKey> Leave(List<Proc> all, Dictionary<int, List<IntPtr>> windows, int front, HashSet<string> keep)
        {
            Dictionary<int, string> paths = all.ToDictionary(p => p.Pid, p => p.Path);
            return new HashSet<ProcessKey>(AppList.Build(all, windows, new Dictionary<ProcessKey, double>(), path => path)
                .Where(i => keep.Contains(i.Id) || i.Members.Any(k => k.Pid == front || keep.Contains(paths[k.Pid]))).SelectMany(i => i.Members));
        }

        public static Outcome Run(Func<MemoryStats> read, Func<List<Proc>> idle, Func<ProcessKey, bool> trim, Action<int> wait)
        {
            var o = new Outcome();
            MemoryStats before = read();
            int waited = 0;
            foreach (Proc p in idle())
            {
                if (trim(p.Key)) o.Asked++;
                MemoryStats now;
                do { wait(60); waited += 60; now = read(); }
                while (now.Modified > before.Modified + Backlog && now.PageFileUsed <= before.PageFileUsed + PagingLimit && waited < Patience);
                if (now.PageFileUsed <= before.PageFileUsed + PagingLimit) continue;
                o.StoppedOnPaging = true;
                break;
            }
            // Let it settle: what an app needs back at once was never freed.
            wait(1500);
            o.Freed = (long)before.Used - (long)read().Used;
            return o;
        }

        public static Outcome Run(Meter meter, HashSet<string> keep)
        {
            return Run(() => meter.Read(new List<Proc>()), () =>
            {
                List<Proc> before = Processes.Snapshot();
                Thread.Sleep(1500);
                List<Proc> after = Processes.Snapshot();
                Dictionary<int, List<IntPtr>> windows = Processes.Windows();
                int self;
                using (Process me = Process.GetCurrentProcess()) self = me.Id;
                return Idle(before, after, Leave(after, windows, Processes.InFront(windows, self), keep));
            }, Processes.Trim, Thread.Sleep);
        }
    }

    /// <summary>
    /// The part of Free Memory that only an administrator may ask for, and off until
    /// somebody turns it on. Windows asks each time, starts a second copy of Boost, and
    /// that copy does what is below and ends. It is told only which of the two parts to
    /// do and reads nothing, so there is nothing to talk it into.
    ///
    /// Emptying the memory cache throws away all that Windows keeps ready. That memory
    /// already counts as available, and the PC reads everything from the disk again, so
    /// it is a choice of its own and its text says so. Emptying every program at once is
    /// left out, because it hits the one in use as well.
    /// </summary>
    public static class Caches
    {
        public const string Argument = "--clear-caches", EverythingArgument = "--empty-memory-cache";
        public const int Refused = -5, Failed = -1;

        /// <summary>Megabytes given back, or one of the two above.</summary>
        public static int Clear(bool own, bool everything)
        {
            if (!Allow("SeIncreaseQuotaPrivilege") || !Allow("SeProfileSingleProcessPrivilege")) return Refused;
            ulong before = Available();
            // The file cache lets go of what it holds. Windows keeps it at hand until something else needs the room.
            bool ok = !own || Native.SetSystemFileCacheSize(new IntPtr(-1), new IntPtr(-1), 0);
            IntPtr buffer = Marshal.AllocHGlobal(24);
            try
            {
                // All that is kept ready, or only what Windows would have thrown away first.
                Marshal.WriteInt32(buffer, everything ? 4 : 5);
                ok &= Native.NtSetSystemInformation(80, buffer, 4) == 0;
                // Pages that are the same in several places are kept once. Windows does this by itself
                // now and then, and some editions never, so a no is not a failure.
                for (int i = 0; i < 24; i += 8) Marshal.WriteInt64(buffer, i, 0);
                if (own) Native.NtSetSystemInformation(130, buffer, 24);
            }
            finally { Marshal.FreeHGlobal(buffer); }
            if (!ok) return Failed;
            Thread.Sleep(1000);
            ulong after = Available();
            return after > before ? (int)((after - before) / 1048576) : 0;
        }

        /// <summary>Lets Windows ask, and waits for the copy to end.</summary>
        public static int Ask(string program, bool own, bool everything)
        {
            try
            {
                using (Process p = Process.Start(new ProcessStartInfo(program, ((own ? Argument : "") + " " + (everything ? EverythingArgument : "")).Trim()) { UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden }))
                    return p == null || !p.WaitForExit(60000) ? Failed : p.ExitCode;
            }
            catch (System.ComponentModel.Win32Exception) { return Refused; }        // the answer was no
        }

        private static bool Allow(string name)
        {
            IntPtr token;
            if (!Native.OpenProcessToken(Native.GetCurrentProcess(), 0x28, out token)) return false;
            try
            {
                var p = new Native.Privilege { Count = 1, Attributes = 2 };
                // It says yes even when it gave nothing, and only the error tells.
                return Native.LookupPrivilegeValue(null, name, out p.Id) && Native.AdjustTokenPrivileges(token, false, ref p, 0, IntPtr.Zero, IntPtr.Zero) && Marshal.GetLastWin32Error() == 0;
            }
            finally { Native.CloseHandle(token); }
        }

        private static ulong Available()
        {
            Native.PerformanceInformation info;
            return Native.K32GetPerformanceInfo(out info, Marshal.SizeOf(typeof(Native.PerformanceInformation))) ? info.PhysicalAvailable.ToUInt64() * info.PageSize.ToUInt64() : 0;
        }
    }

    public enum Category { App, Background, System }

    /// <summary>A program and its helpers, which is what a person means by "an app".</summary>
    public sealed class AppItem
    {
        /// <summary>The program's path, so a tick or a pin outlives a restart of the app.</summary>
        public string Id;
        public string Name, Path;
        public Category Category;
        public ulong Bytes;
        public double Cpu;                      // percent of one core
        public List<ProcessKey> Members = new List<ProcessKey>();
        public List<IntPtr> Windows = new List<IntPtr>();
        public bool Suspended;
    }

    public static class AppList
    {
        /// <summary>What starts other programs for a living. What they start stands on its own.</summary>
        private static readonly HashSet<string> Launchers = new HashSet<string> {
            "explorer", "cmd", "powershell", "pwsh", "bash", "sh", "windowsterminal", "wt", "services", "svchost", "sihost", "taskhostw", "userinit", "conhost", "openconsole",
        };

        public static List<AppItem> Build(List<Proc> all, Dictionary<int, List<IntPtr>> windows, Dictionary<ProcessKey, double> cpu, Func<string, string> nameOf)
        {
            Dictionary<int, Proc> byPid = all.ToDictionary(p => p.Pid);
            var items = new Dictionary<string, AppItem>(StringComparer.OrdinalIgnoreCase);
            foreach (Proc p in all)
            {
                Proc root = Root(p, byPid, windows);
                // Windows' own keep to themselves, whatever started them.
                if (Guard.IsProtected(p.Path.Length > 0 ? p.Path : p.Name)) root = p;
                string id = root.Path.Length > 0 ? root.Path : root.Name;
                // Run as administrator, Boost also sees other people's copies of a program. They stay theirs.
                string whose = (root.Mine ? "" : "|") + id;
                AppItem item;
                if (!items.TryGetValue(whose, out item))
                    items[whose] = item = new AppItem { Id = id, Path = root.Path, Suspended = true, Category = root.Mine && !Guard.IsProtected(id) && !Guard.IsSystemPath(root.Path) ? Category.Background : Category.System };
                item.Members.Add(p.Key);
                item.Bytes += p.Private;
                item.Suspended &= p.Suspended;
                double c;
                if (cpu.TryGetValue(p.Key, out c)) item.Cpu += c;
                List<IntPtr> w;
                if (windows.TryGetValue(p.Pid, out w)) item.Windows.AddRange(w);
            }
            foreach (AppItem item in items.Values)
            {
                if (item.Windows.Count > 0 && item.Path.Length > 0 && !Guard.IsProtected(item.Id) && byPid[item.Members[0].Pid].Mine) item.Category = Category.App;
                item.Name = item.Path.Length > 0 ? nameOf(item.Path) : item.Id;
            }
            return items.Values.ToList();
        }

        /// <summary>One that ended while it was being read has no path, and .NET throws when asked for the folder of nothing.</summary>
        private static bool SameFolder(string a, string b)
        {
            return a.Length > 0 && b.Length > 0 && string.Equals(System.IO.Path.GetDirectoryName(a), System.IO.Path.GetDirectoryName(b), StringComparison.OrdinalIgnoreCase);
        }

        private static Proc Root(Proc p, Dictionary<int, Proc> byPid, Dictionary<int, List<IntPtr>> windows)
        {
            Proc at = p;
            // Counted, because reused numbers can make the parents a circle.
            for (int i = 0; i < 32; i++)
            {
                Proc parent;
                if (Processes.IsOrphan(at, byPid) || !byPid.TryGetValue(at.Ppid, out parent) || !parent.Mine || !at.Mine) break;
                if (Launchers.Contains(Strays.Program(parent.Path)) || Guard.IsProtected(parent.Path)) break;
                // An app opened from another one, like a browser from a chat, is its own.
                if (windows.ContainsKey(at.Pid) && !SameFolder(at.Path, parent.Path)) break;
                at = parent;
            }
            return at;
        }
    }

    /// <summary>What "Installed apps" lists, read from the same place, and the maker's own uninstaller.</summary>
    public sealed class Installed
    {
        public string Name, Publisher, Command, Id, Icon;
        public ulong Bytes;

        /// <summary>"C:\App\app.exe,0" names a file and which of its pictures. Null unless it is a whole path.</summary>
        public static string IconFile(string said)
        {
            if (string.IsNullOrWhiteSpace(said)) return null;
            int comma = said.LastIndexOf(',');
            int number;
            string path = (comma > 2 && int.TryParse(said.Substring(comma + 1).Trim(), out number) ? said.Substring(0, comma) : said).Trim().Trim('"');
            // Never over the network: asking a server that is gone takes half a minute.
            return path.Length > 3 && path[1] == ':' && path[2] == '\\' && path.IndexOfAny(System.IO.Path.GetInvalidPathChars()) < 0 ? path : null;
        }

        /// <summary>
        /// The size is whatever the maker wrote there. Acrobat has been seen claiming
        /// more than all the disks hold, and that is no size at all: 0, for unknown.
        /// </summary>
        public static ulong Believable(ulong claimed, ulong used) { return claimed > used ? 0 : claimed; }

        /// <summary>On every drive, because games are often put on a second one.</summary>
        private static ulong Used()
        {
            ulong used = 0;
            foreach (var d in System.IO.DriveInfo.GetDrives())
                try { if (d.DriveType == System.IO.DriveType.Fixed && d.IsReady) used += (ulong)(d.TotalSize - d.TotalFreeSpace); }
                catch (System.IO.IOException) { }
                catch (UnauthorizedAccessException) { }
            return used == 0 ? ulong.MaxValue : used;
        }

        public static List<Installed> All()
        {
            ulong used = Used();
            var found = new Dictionary<string, Installed>(StringComparer.OrdinalIgnoreCase);
            foreach (var hive in new[] { Microsoft.Win32.RegistryHive.LocalMachine, Microsoft.Win32.RegistryHive.CurrentUser })
                foreach (var view in new[] { Microsoft.Win32.RegistryView.Registry64, Microsoft.Win32.RegistryView.Registry32 })
                    using (var root = Microsoft.Win32.RegistryKey.OpenBaseKey(hive, view))
                    using (var list = root.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"))
                    {
                        if (list == null) continue;
                        foreach (string id in list.GetSubKeyNames())
                            using (var key = Open(list, id))
                            {
                                if (key == null) continue;
                                string name = key.GetValue("DisplayName") as string, command = key.GetValue("UninstallString") as string;
                                // Parts and updates of other programs are hidden there too.
                                if (string.IsNullOrWhiteSpace(name) || string.IsNullOrWhiteSpace(command) || Equals(key.GetValue("SystemComponent"), 1) || key.GetValue("ParentKeyName") != null) continue;
                                object kb = key.GetValue("EstimatedSize");
                                found[name] = new Installed { Id = id, Name = name.Trim(), Publisher = key.GetValue("Publisher") as string ?? "", Command = command, Icon = IconFile(key.GetValue("DisplayIcon") as string), Bytes = kb is int ? Believable((ulong)(uint)(int)kb * 1024, used) : 0 };
                            }
                    }
            return found.Values.OrderByDescending(a => a.Bytes).ThenBy(a => a.Name).ToList();
        }

        /// <summary>One entry that may not be read is left out, and the others still show.</summary>
        private static Microsoft.Win32.RegistryKey Open(Microsoft.Win32.RegistryKey list, string id)
        {
            try { return list.OpenSubKey(id); }
            catch (System.Security.SecurityException) { return null; }
            catch (System.IO.IOException) { return null; }
        }

        /// <summary>
        /// Splits the program from what it is given. Many entries leave out the quotes
        /// around a path with spaces, and running "C:\Program" is a known way to be
        /// tricked, so nothing is guessed: null unless a file that exists is named.
        /// </summary>
        public static string[] Parse(string command, Func<string, bool> exists)
        {
            string c = Environment.ExpandEnvironmentVariables(command).Trim();
            if (c.StartsWith("MsiExec", StringComparison.OrdinalIgnoreCase))
            {
                int brace = c.IndexOf('{');
                // /I would open its repair screen instead.
                return brace < 0 ? null : new[] { System.IO.Path.Combine(Environment.SystemDirectory, "msiexec.exe"), "/X" + c.Substring(brace) };
            }
            string file, rest;
            if (c.StartsWith("\""))
            {
                int end = c.IndexOf('"', 1);
                if (end < 0) return null;
                file = c.Substring(1, end - 1);
                rest = c.Substring(end + 1);
            }
            else
            {
                int end = c.IndexOf(".exe", StringComparison.OrdinalIgnoreCase);
                if (end < 0) return null;
                file = c.Substring(0, end + 4);
                rest = c.Substring(end + 4);
            }
            // A quote inside, as in cmd /c "C:\x.exe": not a path, and .NET throws when asked about it.
            if (file.IndexOfAny(System.IO.Path.GetInvalidPathChars()) >= 0) return null;
            return System.IO.Path.IsPathRooted(file) && exists(file) ? new[] { file, rest.Trim() } : null;
        }
    }

    public sealed class Drive
    {
        public string Root, Name;
        public ulong Free, Total;
        /// <summary>The one Windows is on. Boost always looks there.</summary>
        public bool IsMain;
        /// <summary>A stick or a card has none, and what is deleted there is gone.</summary>
        public bool NoBin;
    }

    public static class Disk
    {
        public static bool HasBin(string path)
        {
            try { return new DriveInfo(Path.GetPathRoot(path)).DriveType == DriveType.Fixed; }
            catch (ArgumentException) { return false; }
        }

        /// <summary>Where a path really leads, every link followed, or null when it cannot be opened.</summary>
        public static string Resolve(string path)
        {
            // Backup semantics is what allows opening a folder. It is opened for no
            // access at all, so a file in use by someone else does not get in the way.
            IntPtr h = Native.CreateFile(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
            if (h == new IntPtr(-1)) return null;
            try
            {
                var name = new StringBuilder(4096);
                int n = Native.GetFinalPathNameByHandle(h, name, name.Capacity, 0);
                if (n <= 0 || n >= name.Capacity) return null;
                string real = name.ToString();
                if (real.StartsWith("\\\\?\\UNC\\")) return "\\\\" + real.Substring(8);
                return real.StartsWith("\\\\?\\") ? real.Substring(4) : real;
            }
            finally { Native.CloseHandle(h); }
        }

        /// <summary>The drives in this PC and on its USB ports. Not the network's, and not a disc.</summary>
        public static List<Drive> Drives()
        {
            var all = new List<Drive>();
            string main = Path.GetPathRoot(Environment.SystemDirectory);
            foreach (DriveInfo d in DriveInfo.GetDrives())
                try
                {
                    // An empty card reader is a drive too, and so is one BitLocker has locked.
                    if ((d.DriveType != DriveType.Fixed && d.DriveType != DriveType.Removable) || !d.IsReady || d.TotalSize <= 0) continue;
                    string label = d.VolumeLabel, letter = d.Name.TrimEnd('\\');
                    all.Add(new Drive { Root = d.Name, Name = (string.IsNullOrWhiteSpace(label) ? d.DriveType == DriveType.Removable ? "USB Drive" : "Local Disk" : label.Trim()) + " (" + letter + ")",
                        Free = (ulong)d.TotalFreeSpace, Total = (ulong)d.TotalSize, IsMain = d.Name.Equals(main, StringComparison.OrdinalIgnoreCase), NoBin = !HasBin(d.Name) });
                }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            return all.OrderByDescending(d => d.IsMain).ThenBy(d => d.Root).ToList();
        }

        /// <summary>
        /// Never deletes for good without a question: on a drive with no Recycle Bin,
        /// or for something too big for it, Windows asks first (the "nuke warning").
        /// </summary>
        public static bool Recycle(IEnumerable<string> paths)
        {
            bool ok = false;
            var t = new Thread(() =>
            {
                var op = new Native.FileOperation { Function = 3, From = string.Join("\0", paths) + "\0\0", Flags = 0x40 | 0x10 | 0x4 | 0x400 | 0x4000 };
                ok = Native.SHFileOperation(ref op) == 0 && !op.Aborted;
            });
            // The shell's own parts want a thread of this kind.
            t.SetApartmentState(ApartmentState.STA);
            t.Start();
            t.Join();
            return ok;
        }

        public static ulong BinBytes()
        {
            var info = new Native.BinInfo { Size = Marshal.SizeOf(typeof(Native.BinInfo)) };
            return Native.SHQueryRecycleBin(null, ref info) == 0 ? (ulong)info.Bytes : 0;
        }

        /// <summary>No confirmation of its own: Boost has just asked.</summary>
        public static bool EmptyBin() { return Native.SHEmptyRecycleBin(IntPtr.Zero, null, 7) == 0; }

        /// <summary>Name and command line of my programs, for "is something using this".</summary>
        public static List<KeyValuePair<string, string>> Running()
        {
            return Processes.Snapshot().Where(p => p.Mine).Select(p => new KeyValuePair<string, string>(
                Strays.Program(p.Path), WithLongNames(p.Path + " " + Processes.CommandLine(p.Pid) + " " + (Processes.Folder(p.Pid) ?? "")))).ToList();
        }

        private static readonly Regex ShortName = new Regex(@"[A-Za-z]:[\\/][^"":*?<>|\r\n]*?~\d[^\s"":*?<>|;,]*");

        /// <summary>
        /// For a user name that is long or has a space, Windows gives programs a Temp
        /// folder like C:\Users\ANNASM~1. The same folder by another name must still
        /// count as in use, so the full names are put behind.
        /// </summary>
        public static string WithLongNames(string line)
        {
            return line.IndexOf('~') < 0 ? line : line + " " + ShortName.Replace(line, m => LongName(m.Value.Replace('/', '\\')));
        }

        private static string LongName(string path)
        {
            // What comes last may be gone, or cut off at a space, so from there up.
            for (string at = path, rest = ""; ; )
            {
                var full = new StringBuilder(4096);
                int n = Native.GetLongPathName(at, full, full.Capacity);
                if (n > 0 && n < full.Capacity) return full + rest;
                int cut = at.LastIndexOf('\\');
                if (cut < 3) return path;
                rest = at.Substring(cut) + rest;
                at = at.Substring(0, cut);
            }
        }
    }
}
