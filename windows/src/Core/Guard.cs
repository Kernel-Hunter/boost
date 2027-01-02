using System;
using System.Collections.Generic;
using System.Globalization;

namespace Boost
{
    /// <summary>
    /// Processes that can never be closed, paused or trimmed. Ending some of these
    /// stops Windows on the spot; others take the desktop, the sign-in or sound
    /// with them. Not configurable, and every addition needs a test.
    /// </summary>
    public static class Guard
    {
        private static readonly HashSet<string> Names = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            // Ending one of these is a blue screen.
            "System", "Registry", "Memory Compression", "Secure System", "smss", "csrss", "wininit", "services", "lsass", "lsaiso", "svchost",
            // The desktop, sign-in and input.
            "winlogon", "dwm", "explorer", "sihost", "fontdrvhost", "ctfmon", "taskhostw", "logonui", "userinit",
            "ShellExperienceHost", "StartMenuExperienceHost", "SearchHost", "TextInputHost", "ShellHost",
            "ApplicationFrameHost", "RuntimeBroker", "dllhost", "conhost", "OpenConsole", "audiodg", "spoolsv", "WUDFHost",
            // Pausing the virus scanner is what malware does.
            "MsMpEng", "NisSrv", "SecurityHealthService", "SecurityHealthSystray", "MpDefenderCoreService",
            // Itself: a stopped Boost could wake nothing. And the paid one, which would stand beside it.
            "Boost", "Boost Pro",
        };

        /// <summary>Whole names only, or an app called "Explorer Plus" could never be closed.</summary>
        public static bool IsProtected(string pathOrName)
        {
            string leaf = Strays.Leaf(pathOrName ?? "");
            if (leaf.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) leaf = leaf.Substring(0, leaf.Length - 4);
            // No name means it could not be read, and what cannot be read is not ours.
            return leaf.Length == 0 || Names.Contains(leaf);
        }

        public static bool IsSystemPath(string path)
        {
            string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            if (windows.Length == 0) windows = "C:\\Windows";
            return path != null && path.StartsWith(windows.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase);
        }
    }

    public static class Format
    {
        public static string Bytes(ulong bytes)
        {
            double gb = bytes / 1073741824.0, mb = bytes / 1048576.0;
            if (gb >= 100) return gb.ToString("0", CultureInfo.InvariantCulture) + " GB";
            if (gb >= 1) return gb.ToString("0.00", CultureInfo.InvariantCulture) + " GB";
            if (mb >= 1 || bytes == 0) return mb.ToString("0", CultureInfo.InvariantCulture) + " MB";
            return (bytes / 1024.0).ToString("0", CultureInfo.InvariantCulture) + " KB";
        }

        /// <summary>For what is large: a disk, or all the memory there is.</summary>
        public static string Whole(ulong bytes)
        {
            double gb = bytes / 1073741824.0;
            return gb >= 1000 ? (gb / 1024).ToString("0.0", CultureInfo.InvariantCulture) + " TB" : gb >= 1 ? Math.Round(gb).ToString("0", CultureInfo.InvariantCulture) + " GB" : Bytes(bytes);
        }
        /// <summary>One figure after the point, for a card.</summary>
        public static string Short(ulong bytes) { double gb = bytes / 1073741824.0; return gb >= 1 && gb < 100 ? gb.ToString("0.0", CultureInfo.InvariantCulture) + " GB" : Bytes(bytes); }

        public static string Count(int n, string one, string many) { return n + " " + (n == 1 ? one : many); }

        public static string Ago(TimeSpan t)
        {
            if (t.TotalMinutes < 1) return "under a minute";
            if (t.TotalHours < 1) return Count((int)t.TotalMinutes, "minute", "minutes");
            if (t.TotalDays < 1) return Count((int)t.TotalHours, "hour", "hours");
            return Count((int)t.TotalDays, "day", "days");
        }
    }

    public enum MemoryLevel { Easy, Busy, Tight }

    public sealed class MemoryStats
    {
        public ulong Total, Available, App, Kernel, Compressed, Modified, Cached, Free, PageFileUsed, Commit, CommitLimit;
        /// <summary>Windows' own low-memory signal, the one it sends to every app.</summary>
        public bool LowSignal;

        /// <summary>What Windows said about its own memory, for a report.</summary>
        public string KernelParts = "";

        /// <summary>
        /// One of Windows' counters, or nothing when it is more than it can be. Right after the
        /// caches are cleared one can fall a little below zero. Windows counts pages in 32 bits,
        /// so that reads as just under 16384 GB, and on one PC it filled the whole ring.
        /// </summary>
        public static ulong Counted(ulong value, ulong most) { return value <= most ? value : 0; }

        /// <summary>
        /// Adds up what Windows holds itself, and leaves out a figure that cannot be true.
        /// What is left out shows as Other.
        /// </summary>
        public static ulong Holds(ulong inUse, params ulong[] parts)
        {
            ulong sum = 0;
            foreach (ulong part in parts) if (part <= inUse - sum) sum += part;
            return sum;
        }

        /// <summary>
        /// What in this reading cannot be true, with the figures, or null. Generous, because
        /// the parts are read a moment apart: an app can end in between.
        /// </summary>
        public string Odd(ulong kernelSaid)
        {
            if (Total == 0) return null;
            string what = Available > Total ? "More available than there is" : kernelSaid > Kernel + Total / 50 ? "Windows' own memory"
                : App + Kernel + Compressed + Cached + Free > Total + Total / 4 ? "The parts are more than the whole" : null;
            return what == null ? null : what + ". Total " + Format.Bytes(Total) + ", available " + Format.Bytes(Available) + ", apps " + Format.Bytes(App) + ", compressed " + Format.Bytes(Compressed)
                + ", cached " + Format.Bytes(Cached) + ", free " + Format.Bytes(Free) + ", Windows: " + KernelParts;
        }
        /// <summary>As Odd found it when this was read.</summary>
        public string Impossible;

        public ulong Used { get { return Total > Available ? Total - Available : 0; } }
        public double Pressure { get { return Total == 0 ? 0 : (double)Used / Total; } }
        public ulong Other
        {
            get
            {
                ulong known = App + Kernel + Compressed + Cached + Free;
                return Total > known ? Total - known : 0;
            }
        }

        /// <summary>
        /// Commit counts as well as RAM. At its limit allocations fail and apps
        /// crash, even with memory to spare. macOS has no such limit.
        /// </summary>
        public MemoryLevel Level
        {
            get
            {
                if (Total == 0) return MemoryLevel.Easy;
                double free = (double)Available / Total;
                double commit = CommitLimit == 0 ? 0 : (double)Commit / CommitLimit;
                if (LowSignal || free < 0.05 || commit > 0.95) return MemoryLevel.Tight;
                return free < 0.12 || commit > 0.88 ? MemoryLevel.Busy : MemoryLevel.Easy;
            }
        }

        public string StatusText
        {
            get { return Level == MemoryLevel.Tight ? "Out of room" : Level == MemoryLevel.Busy ? "Getting busy" : "Plenty of headroom"; }
        }
    }
}
