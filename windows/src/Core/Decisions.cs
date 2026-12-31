using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace Boost
{
    public enum Fix { None, Close, Pause, FreeMemory, Strays, Disk }

    public sealed class Finding
    {
        public string Id, Title, Detail, AppId;
        public Fix Fix;
        /// <summary>Slowing the PC now, rather than worth knowing.</summary>
        public bool Serious;
    }

    /// <summary>
    /// Works out what, if anything, is slowing the PC down, and says it plainly.
    /// Pure: readings in, findings out. The rules lean toward saying nothing,
    /// because naming the wrong app is worse than naming none.
    /// </summary>
    public static class Diagnosis
    {
        public sealed class App
        {
            public string Id, Name;
            public ulong Bytes;
            public double Cpu;          // percent of one core
            public int BusyReadings;    // readings in a row it has been working hard
        }

        public sealed class Input
        {
            public MemoryStats Memory = new MemoryStats();
            public List<App> Apps = new List<App>();
            public int StrayCount;
            public ulong StrayBytes, DiskFree, DiskTotal;
            public int Cores = 1;
        }

        /// <summary>A build or an export starting is not a fault, so it takes a few readings.</summary>
        public const double BusyCpu = 80;
        public const int BusyReadings = 4;
        private const ulong GB = 1073741824;

        public static List<Finding> Findings(Input now)
        {
            var found = new List<Finding>();
            App biggest = now.Apps.OrderByDescending(a => a.Bytes).FirstOrDefault();

            if (now.Memory.Level != MemoryLevel.Easy)
            {
                // Closing one app only helps if that app holds a real share.
                App culprit = biggest != null && biggest.Bytes * 5 >= now.Memory.Total ? biggest : null;
                found.Add(new Finding
                {
                    Id = "memory", Serious = true,
                    Title = now.Memory.Level == MemoryLevel.Tight ? "Memory has run out" : "Memory is getting tight",
                    Detail = culprit != null ? culprit.Name + " uses " + Format.Bytes(culprit.Bytes) + "."
                        : "No app that Boost may close stands out.",
                    Fix = culprit != null ? Fix.Close : Fix.FreeMemory, AppId = culprit == null ? null : culprit.Id,
                });
            }

            if (now.DiskTotal > 0 && (now.DiskFree < 10 * GB || now.DiskFree * 10 < now.DiskTotal))
            {
                bool serious = now.DiskFree < 15 * GB;
                found.Add(new Finding
                {
                    Id = "disk", Serious = serious, Fix = Fix.Disk,
                    Title = serious ? "Your disk is almost full" : "Your disk is filling up",
                    Detail = Format.Bytes(now.DiskFree) + " left. Windows needs free space for its page file and to update.",
                });
            }

            App hard = now.Apps.Where(a => a.BusyReadings >= BusyReadings).OrderByDescending(a => a.Cpu).FirstOrDefault();
            if (hard != null)
            {
                int cores = (int)Math.Round(hard.Cpu / 100);
                found.Add(new Finding
                {
                    Id = "cpu-" + hard.Id, Fix = Fix.Pause, AppId = hard.Id, Serious = hard.Cpu >= now.Cores * 50,
                    Title = cores >= 2 ? hard.Name + " is using " + cores + " of " + now.Cores + " cores" : hard.Name + " is keeping a core busy",
                    Detail = "Fine if you asked it to do something. If not, pause it and see what gets faster.",
                });
            }

            if (now.StrayCount > 0 && now.StrayBytes >= 100 * 1048576UL)
                found.Add(new Finding
                {
                    Id = "strays", Fix = Fix.Strays,
                    Title = now.StrayCount == 1 ? "1 leftover process holds " + Format.Bytes(now.StrayBytes)
                        : now.StrayCount + " leftover processes hold " + Format.Bytes(now.StrayBytes),
                    Detail = "Developer tools still running after what started them closed.",
                });

            return found.Where(f => f.Serious).Concat(found.Where(f => !f.Serious)).ToList();
        }

        public static string Headline(List<Finding> found)
        {
            if (found.Count > 0 && found[0].Serious) return found[0].Title;
            if (found.Count == 0) return "Nothing is slowing your PC down";
            return "Nothing urgent, " + Format.Count(found.Count, "thing", "things") + " worth a look";
        }
    }

    /// <summary>
    /// Decides when to speak up about memory. It never closes anything: the moment
    /// memory is tight is the moment you have the most open.
    /// </summary>
    public sealed class Alerts
    {
        public static readonly TimeSpan Cooldown = TimeSpan.FromMinutes(15);
        public static readonly TimeSpan Sustained = TimeSpan.FromSeconds(60);
        private DateTime? tightSince, last;
        private bool fired;

        /// <summary>
        /// Once per stretch of high pressure, and only after a full minute of it.
        /// An alert for a spike that has already passed teaches people to ignore them.
        /// </summary>
        public bool Evaluate(bool tight, DateTime now)
        {
            if (!tight) { tightSince = null; fired = false; return false; }
            if (tightSince == null) tightSince = now;
            if (fired || now - tightSince.Value < Sustained) return false;
            if (last != null && now - last.Value < Cooldown) return false;
            fired = true;
            last = now;
            return true;
        }
    }

    /// <summary>
    /// Once when the page file grows past the line, and not while it stays there. What
    /// is in it at the start, or when the line is moved, is how this PC is, and no news.
    /// </summary>
    public sealed class PageAlerts
    {
        private ulong line;
        private bool above;
        private DateTime? last;
        public bool Evaluate(ulong used, ulong limit, DateTime now)
        {
            bool over = used >= limit, crossed = line == limit && !above && over;
            line = limit;
            above = over;
            if (!crossed || (last != null && now - last.Value < Alerts.Cooldown)) return false;
            last = now;
            return true;
        }
    }

    /// <summary>
    /// Which processes Boost froze, so a crash cannot leave them frozen. The start
    /// time is kept beside each pid: Windows reuses numbers within minutes, not
    /// only after a restart, and waking a stranger would be wrong.
    /// </summary>
    public static class Lease
    {
        public static string Serialize(IEnumerable<ProcessKey> keys)
        {
            return string.Concat(keys.OrderBy(k => k.Pid).Select(k => k.Pid + ":" + k.Start + "\n"));
        }

        public static List<ProcessKey> Parse(string text)
        {
            var keys = new List<ProcessKey>();
            foreach (string line in (text ?? "").Split('\n'))
            {
                string[] parts = line.Trim().Split(':');
                int pid; long start;
                if (parts.Length == 2 && int.TryParse(parts[0], out pid) && long.TryParse(parts[1], out start) && pid > 4)
                    keys.Add(new ProcessKey(pid, start));
            }
            return keys;
        }

        public static void Write(string file, ICollection<ProcessKey> keys)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            if (keys.Count == 0) { File.Delete(file); return; }
            // Swapped in whole: a crash halfway through must not leave half a list.
            string next = file + ".new";
            File.WriteAllText(next, Serialize(keys));
            if (File.Exists(file)) File.Replace(next, file, null); else File.Move(next, file);
        }

        public static List<ProcessKey> Read(string file)
        {
            try { return Parse(File.ReadAllText(file)); }
            catch (IOException) { return new List<ProcessKey>(); }
            catch (UnauthorizedAccessException) { return new List<ProcessKey>(); }
        }
    }

    /// <summary>A week of memory pressure, one reading a minute, that survives quitting.</summary>
    public sealed class History
    {
        public const int Capacity = 7 * 24 * 60;
        public struct Sample { public long Time; public byte Pressure; }
        public readonly List<Sample> Samples = new List<Sample>();
        private static readonly DateTime Epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);

        public static long Seconds(DateTime utc) { return (long)(utc - Epoch).TotalSeconds; }

        public bool Record(DateTime utc, double pressure)
        {
            long now = Seconds(utc);
            // A clock moved backwards would otherwise block recording until it
            // caught up, and leave readings from the future in the chart.
            Samples.RemoveAll(s => s.Time > now);
            if (Samples.Count > 0 && now - Samples[Samples.Count - 1].Time < 60) return false;
            Samples.Add(new Sample { Time = now, Pressure = (byte)Math.Max(0, Math.Min(100, Math.Round(pressure * 100))) });
            if (Samples.Count > Capacity) Samples.RemoveRange(0, Samples.Count - Capacity);
            return true;
        }

        /// <summary>
        /// Equal slices of time, each with its highest reading: averaging would hide
        /// exactly the spike the chart is there to show. -1 where Boost was not running.
        /// </summary>
        public int[] Points(TimeSpan range, DateTime utc, int buckets)
        {
            var result = Enumerable.Repeat(-1, buckets).ToArray();
            long end = Seconds(utc), span = (long)range.TotalSeconds;
            foreach (Sample s in Samples)
            {
                long into = s.Time - (end - span);
                if (into < 0 || into > span) continue;
                int b = (int)Math.Min(buckets - 1, into * buckets / span);
                result[b] = Math.Max(result[b], s.Pressure);
            }
            return result;
        }

        public void Save(string file)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            File.WriteAllLines(file, Samples.Select(s => s.Time + " " + s.Pressure));
        }

        public static History Load(string file)
        {
            var h = new History();
            if (!File.Exists(file)) return h;
            foreach (string line in File.ReadAllLines(file))
            {
                string[] p = line.Split(' ');
                long t; byte v;
                if (p.Length == 2 && long.TryParse(p[0], out t) && byte.TryParse(p[1], out v)) h.Samples.Add(new Sample { Time = t, Pressure = v });
            }
            return h;
        }
    }

    /// <summary>Lays out sizes as a map in which a bigger tile is a bigger folder.</summary>
    public static class Treemap
    {
        public struct Tile { public double X, Y, W, H; }

        /// <summary>Squarified, so tiles stay close to square and a label fits. Weights must be sorted, largest first.</summary>
        public static Tile[] Layout(IList<double> weights, double width, double height)
        {
            var tiles = new Tile[weights.Count];
            double sum = weights.Sum(), x = 0, y = 0, w = width, h = height;
            if (sum <= 0 || width <= 0 || height <= 0) return tiles;
            double scale = width * height / sum;
            int i = 0;
            while (i < weights.Count)
            {
                double side = Math.Min(w, h), row = 0, worst = double.MaxValue;
                int j = i;
                while (j < weights.Count)
                {
                    double area = row + weights[j] * scale, big = weights[i] * scale, small = Math.Max(1e-9, weights[j] * scale);
                    double ratio = Math.Max(side * side * big / (area * area), area * area / (side * side * small));
                    if (j > i && ratio > worst) break;
                    worst = ratio; row = area; j++;
                }
                double thick = side <= 0 ? 0 : row / side, at = 0;
                for (; i < j; i++)
                {
                    double len = thick <= 0 ? 0 : weights[i] * scale / thick;
                    tiles[i] = w >= h ? new Tile { X = x, Y = y + at, W = thick, H = len } : new Tile { X = x + at, Y = y, W = len, H = thick };
                    at += len;
                }
                if (w >= h) { x += thick; w = Math.Max(0, w - thick); } else { y += thick; h = Math.Max(0, h - thick); }
            }
            return tiles;
        }
    }
}
