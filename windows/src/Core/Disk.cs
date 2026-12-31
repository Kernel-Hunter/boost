using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Boost
{
    /// <summary>The real location of things, and how big they are.</summary>
    public static class Files
    {
        /// <summary>
        /// Junctions as well as symlinks: Windows makes junctions without asking for
        /// any right, so they are the likelier trap here.
        /// </summary>
        public static bool IsLink(FileSystemInfo f)
        {
            try { return (f.Attributes & FileAttributes.ReparsePoint) != 0; }
            catch (IOException) { return true; }
            catch (UnauthorizedAccessException) { return true; }
        }

        public static bool IsInside(string path, string root)
        {
            // Whole components: a bare prefix would put C:\proj-evil inside C:\proj.
            return path.StartsWith(root.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase);
        }

        public static IEnumerable<FileSystemInfo> Children(string folder)
        {
            try { return new DirectoryInfo(folder).GetFileSystemInfos(); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            return new FileSystemInfo[0];
        }

        public static IEnumerable<DirectoryInfo> Folders(string folder)
        {
            return Children(folder).OfType<DirectoryInfo>().Where(f => !IsLink(f));
        }

        public sealed class Size
        {
            public ulong Bytes;
            public DateTime Newest = DateTime.MinValue;
            /// <summary>Counts when it came here too: a copy keeps the date of the original, so a file from today can look years old.</summary>
            public DateTime Arrived = DateTime.MinValue;
            public void See(FileSystemInfo f)
            {
                if (f.LastWriteTimeUtc > Newest) Newest = f.LastWriteTimeUtc;
                if (f.LastWriteTimeUtc > Arrived) Arrived = f.LastWriteTimeUtc;
                if (f.CreationTimeUtc > Arrived) Arrived = f.CreationTimeUtc;
            }
        }

        public static Size Measure(string path, Func<bool> cancelled)
        {
            var size = new Size();
            var file = new FileInfo(path);
            if (file.Exists)
            {
                if (!IsLink(file)) { size.Bytes = (ulong)file.Length; size.See(file); }
                return size;
            }
            var stack = new Stack<string>();
            stack.Push(path);
            while (stack.Count > 0 && !cancelled())
                foreach (FileSystemInfo f in Children(stack.Pop()))
                {
                    if (IsLink(f)) continue;
                    size.See(f);
                    var asFile = f as FileInfo;
                    if (asFile == null) { stack.Push(f.FullName); continue; }
                    // Gone since it was listed, as files in a busy cache are.
                    try { size.Bytes += (ulong)asFile.Length; } catch (IOException) { }
                }
            return size;
        }
    }

    /// <summary>
    /// A category of reclaimable disk space. One rule: deleting it loses no work,
    /// because the tool that made it fetches or builds it again.
    /// </summary>
    public sealed class CleanupTarget
    {
        public string Id, Name, Detail;
        /// <summary>What to think about first, or null when there is nothing. Only rows without one are "safe".</summary>
        public string Caution;
        public List<string> Paths = new List<string>();
        /// <summary>Leave anything newer than this alone.</summary>
        public int MinimumAgeDays;
        public ulong Bytes, HeldBytes;
        public string HeldBy;
        public bool IsBin { get { return Id == "trash"; } }
    }

    /// <summary>Counted from several threads at once.</summary>
    public sealed class CleanResult
    {
        private long bytes;
        private int removed, skipped;
        public int Refused;
        public ulong Bytes { get { return (ulong)Interlocked.Read(ref bytes); } }
        public int Removed { get { return removed; } }
        public int Skipped { get { return skipped; } }
        public void Went(ulong size) { Interlocked.Add(ref bytes, (long)size); Interlocked.Increment(ref removed); }
        public void Skip() { Interlocked.Increment(ref skipped); }
    }

    public static class DiskScan
    {
        private static readonly string[] BrowserData = {
            @"AppData\Local\Google\Chrome\User Data", @"AppData\Local\Google\Chrome Beta\User Data", @"AppData\Local\Microsoft\Edge\User Data",
            @"AppData\Local\BraveSoftware\Brave-Browser\User Data", @"AppData\Local\Vivaldi\User Data", @"AppData\Local\Chromium\User Data",
        };
        /// <summary>The names Chromium gives its caches. "Cache" is too plain to trust alone, see IsWebCache.</summary>
        private static readonly string[] WebCaches = { "Cache", "Code Cache", "GPUCache", "ShaderCache", "GrShaderCache", "DawnCache", "DawnWebGPUCache", "DawnGraphiteCache", "GraphiteDawnCache" };

        /// <summary>
        /// Every folder that may be cleaned, below the home folder. Written out a second
        /// time on purpose, and not taken from the rows: a slip in a row must not be able
        /// to widen the check that is there to catch it.
        /// </summary>
        private static readonly string[] AllowedRoots = {
            @"AppData\Local\npm-cache\_cacache", @"AppData\Local\npm-cache\_logs", @"AppData\Local\npm-cache\_npx", @".npm\_cacache",
            @"AppData\Local\Yarn\Cache", @"AppData\Local\pnpm-cache", @".bun\install\cache",
            @"AppData\Local\pip\Cache", @"AppData\Local\uv\cache", @".cargo\registry", @".cargo\git", @"AppData\Local\go-build", @"go\pkg\mod",
            @".nuget\packages", @"AppData\Local\NuGet\v3-cache", @"AppData\Local\NuGet\plugins-cache", @".gradle\caches",
            @"AppData\Local\ms-playwright", @".cache\puppeteer", @"AppData\Local\Cypress\Cache", @".cache\pre-commit",
            @"AppData\Local\Temp", @"AppData\Local\CrashDumps", @"AppData\Local\D3DSCache",
        };

        public static List<CleanupTarget> Targets(string home)
        {
            Func<string, string, string, string, string[], CleanupTarget> row = (id, name, detail, caution, paths) =>
                new CleanupTarget { Id = id, Name = name, Detail = detail, Caution = caution, Paths = paths.Select(p => Path.Combine(home, p)).ToList() };
            var none = new string[0];

            var browsers = row("browsers", "Browser caches", "Web pages and scripts kept to load sites faster. Logins, history and bookmarks are kept elsewhere.", null, none);
            foreach (string data in BrowserData)
                foreach (DirectoryInfo profile in Files.Folders(Path.Combine(home, data))) AddWebCaches(profile.FullName, browsers.Paths);

            var apps = row("inside-apps", "Caches inside apps", "Apps built like a browser (Slack, Discord, VS Code) keep web pages and scripts among their files. Logins, chats and settings are never part of it.", null, none);
            foreach (DirectoryInfo app in Files.Folders(Path.Combine(home, @"AppData\Roaming")))
            {
                AddWebCaches(app.FullName, apps.Paths);
                foreach (DirectoryInfo sub in Files.Folders(app.FullName).Where(f => !WebCaches.Contains(f.Name))) AddWebCaches(sub.FullName, apps.Paths);
            }

            var temp = row("temp", "Temporary files", "Left in your Temp folder and untouched for over a week.", "Some programs keep things here that they should not", new[] { @"AppData\Local\Temp" });
            temp.MinimumAgeDays = 7;

            return new List<CleanupTarget> {
                row("trash", "Recycle Bin", "Files you already deleted. If something in there still matters, take it out first.", "Gone for good once emptied", none),
                browsers, apps,
                row("js", "npm, Yarn, pnpm and Bun caches", "Packages kept for reinstalls. All download again on demand. No project's node_modules is touched.", null,
                    new[] { @"AppData\Local\npm-cache\_cacache", @"AppData\Local\npm-cache\_logs", @".npm\_cacache", @"AppData\Local\Yarn\Cache", @"AppData\Local\pnpm-cache", @".bun\install\cache" }),
                row("npx", "Tools run with npx", "Each downloads again when you run it. The ones in use stay.", "Some AI tools keep what they remember in here", new[] { @"AppData\Local\npm-cache\_npx" }),
                row("python", "pip and uv caches", "Downloaded wheels and build artefacts. No virtualenv is touched.", null, new[] { @"AppData\Local\pip\Cache", @"AppData\Local\uv\cache" }),
                row("rust", "Cargo registry cache", "Downloaded crates. Cargo fetches what a build needs. Your installed tools stay.", null,
                    new[] { @".cargo\git", @".cargo\registry\cache", @".cargo\registry\src", @".cargo\registry\index" }),
                row("go", "Go build cache", "Compiled packages. The next build of each project compiles them again.", null, new[] { @"AppData\Local\go-build" }),
                row("go-modules", "Go modules", "The source of every package your Go projects ever used.", "Every Go project downloads what it needs again", new[] { @"go\pkg\mod" }),
                row("nuget-http", "NuGet download cache", "Package lists and downloads. NuGet fetches them again.", null, new[] { @"AppData\Local\NuGet\v3-cache", @"AppData\Local\NuGet\plugins-cache" }),
                row("nuget", "NuGet packages", "Every package your .NET projects ever restored, all versions.", "Projects need a restore before they build", new[] { @".nuget\packages" }),
                row("gradle", "Gradle caches", "Downloaded dependencies and build caches. Gradle fetches them again.", null, new[] { @".gradle\caches" }),
                row("hooks", "Commit hook tools", "What pre-commit set up to check your commits.", "The next commit in each project sets them up again", new[] { @".cache\pre-commit" }),
                row("test-browsers", "Test browsers", "Whole browsers that Playwright, Puppeteer and Cypress downloaded for automated tests.", "Tests fail until you install them again",
                    new[] { @"AppData\Local\ms-playwright", @".cache\puppeteer", @"AppData\Local\Cypress\Cache" }),
                row("shaders", "Graphics shader cache", "Shaders Windows prepared for games and apps. It makes them again.", null, new[] { @"AppData\Local\D3DSCache" }),
                row("crash-dumps", "Crash dumps", "Memory snapshots of programs that crashed.", "Useful if you are chasing a problem", new[] { @"AppData\Local\CrashDumps" }),
                temp,
            };
        }

        private static void AddWebCaches(string folder, List<string> into)
        {
            into.AddRange(WebCaches.Select(n => Path.Combine(folder, n)).Where(IsWebCache));
        }

        /// <summary>
        /// Takes proof, not a name: an app of another kind may keep your only copy in
        /// a folder called Cache. Chromium's own marker files must be there.
        /// </summary>
        public static bool IsWebCache(string folder)
        {
            if (!WebCaches.Contains(Path.GetFileName(folder)) || !Directory.Exists(folder)) return false;
            string parent = Path.GetDirectoryName(folder), above = Path.GetDirectoryName(parent);
            bool chromium = new[] { parent, above }.Any(d => d != null && File.Exists(Path.Combine(d, "Local State")));
            if (!chromium) return false;
            return Path.GetFileName(folder) != "Cache" || Directory.Exists(Path.Combine(folder, "Cache_Data"))
                || (File.Exists(Path.Combine(folder, "index")) && File.Exists(Path.Combine(folder, "data_0")));
        }

        /// <summary>
        /// The last line of defence before anything is removed. The rows are only as
        /// good as the next edit to them, so every deletion is checked again, against
        /// the resolved path, right before it happens. A link in a cache that points at
        /// your documents is how tools like this destroy data.
        /// </summary>
        /// <param name="proven">A folder seen to be a web cache before cleaning took the files that show it.</param>
        public static bool IsSafeToDelete(string path, string home, Func<string, string> resolve, string proven = null)
        {
            if (string.IsNullOrEmpty(path) || !Path.IsPathRooted(path) || path.Split('\\', '/').Contains("..")) return false;
            string real = resolve(path), realHome = resolve(home);
            // Fail closed: what cannot be resolved cannot be vouched for.
            if (real == null || realHome == null || !Files.IsInside(real, realHome)) return false;
            if (AllowedRoots.Any(r => Files.IsInside(real, Path.Combine(realHome, r)))) return true;
            // Inside a web cache of a browser or app, and never the profile around it.
            foreach (string area in new[] { @"AppData\Local", @"AppData\Roaming" })
            {
                string root = Path.Combine(realHome, area);
                for (string at = Path.GetDirectoryName(real); at != null && Files.IsInside(at, root); at = Path.GetDirectoryName(at))
                    if (IsWebCache(at) || at.Equals(proven, StringComparison.OrdinalIgnoreCase)) return true;
            }
            return false;
        }

        /// <summary>What a row would remove: the things directly inside its folders, never the folders themselves.</summary>
        public static IEnumerable<FileSystemInfo> Entries(CleanupTarget t)
        {
            return t.Paths.Where(p => Directory.Exists(p) && !Files.IsLink(new DirectoryInfo(p))).SelectMany(Files.Children);
        }

        /// <summary>
        /// Windows will not delete a running .exe, but it happily deletes the scripts a
        /// running node or python was started from. So what any program was started from
        /// or was given on its command line stays. Pairs are name and command line.
        /// </summary>
        public static string HeldBy(string entry, IEnumerable<KeyValuePair<string, string>> running)
        {
            string path = entry.TrimEnd('\\');
            foreach (KeyValuePair<string, string> r in running)
            {
                string line = r.Value.Replace('/', '\\');
                for (int i = line.IndexOf(path, StringComparison.OrdinalIgnoreCase); i >= 0; i = line.IndexOf(path, i + 1, StringComparison.OrdinalIgnoreCase))
                {
                    int end = i + path.Length;
                    if (end == line.Length || "\\\" ".IndexOf(line[end]) >= 0) return r.Key;
                }
            }
            return null;
        }

        private static bool TooNew(CleanupTarget t, FileSystemInfo f, Files.Size size, DateTime utc)
        {
            size.See(f);
            return t.MinimumAgeDays > 0 && (utc - size.Arrived).TotalDays < t.MinimumAgeDays;
        }

        public static void Measure(CleanupTarget t, IList<KeyValuePair<string, string>> running, DateTime utc, Func<bool> cancelled)
        {
            t.Bytes = t.HeldBytes = 0;
            t.HeldBy = null;
            foreach (FileSystemInfo f in Entries(t))
            {
                if (cancelled()) return;
                if (Files.IsLink(f)) continue;
                Files.Size size = Files.Measure(f.FullName, cancelled);
                if (TooNew(t, f, size, utc)) continue;
                string by = HeldBy(f.FullName, running);
                if (by != null) { t.HeldBytes += size.Bytes; t.HeldBy = by; } else t.Bytes += size.Bytes;
            }
        }

        /// <param name="gone">Told the size of each file as it goes, from several threads at once.</param>
        public static CleanResult Clean(CleanupTarget t, string home, IList<KeyValuePair<string, string>> running, DateTime utc, Func<string, string> resolve, Action<ulong> gone = null)
        {
            var result = new CleanResult();
            string proven = null, provenFor = null;
            var go = new List<FileSystemInfo>();
            gone = gone ?? delegate { };
            foreach (FileSystemInfo f in Entries(t))
            {
                string folder = Path.GetDirectoryName(f.FullName);
                if (folder != provenFor)
                {
                    provenFor = folder;
                    proven = resolve(folder);
                    if (proven != null && !IsWebCache(proven)) proven = null;
                }
                if (Files.IsLink(f) || HeldBy(f.FullName, running) != null) { result.Skip(); continue; }
                if (!IsSafeToDelete(f.FullName, home, resolve, proven)) { result.Refused++; continue; }
                if (t.MinimumAgeDays > 0 && TooNew(t, f, Files.Measure(f.FullName, () => false), utc)) { result.Skip(); continue; }
                go.Add(f);
                // Soon after the check, because something may begin to use it. Where age counts, at once.
                if (go.Count < (t.MinimumAgeDays > 0 ? 1 : 200)) continue;
                Remove(go, result, gone);
                go.Clear();
            }
            Remove(go, result, gone);
            return result;
        }

        /// <summary>A cache is mostly tiny files, and Windows spends its time on each one, not on their size. So several go at once.</summary>
        private static readonly ParallelOptions Several = new ParallelOptions { MaxDegreeOfParallelism = Math.Max(2, Math.Min(8, Environment.ProcessorCount)) };

        /// <summary>
        /// By hand and not Directory.Delete(recursive), which stops at the first file
        /// in use. One level of folders after the other: what is in a level is listed,
        /// its files go, then the level below. A link is never entered: the walk ends at
        /// it and it is left there. Each folder is asked again right before it is opened,
        /// because it was listed a moment ago.
        /// </summary>
        private static void Remove(List<FileSystemInfo> start, CleanResult result, Action<ulong> gone)
        {
            var folders = new List<string>();
            IEnumerable<FileSystemInfo> level = start;
            while (true)
            {
                var below = new List<string>();
                var files = new List<FileInfo>();
                foreach (FileSystemInfo f in level)
                {
                    if (Files.IsLink(f)) { result.Skip(); continue; }
                    var file = f as FileInfo;
                    if (file != null) files.Add(file); else below.Add(f.FullName);
                }
                Parallel.ForEach(files, Several, f => Remove(f, result, gone));
                if (below.Count == 0) break;
                folders.AddRange(below);
                var found = new ConcurrentBag<FileSystemInfo>();
                Parallel.ForEach(below, Several, folder =>
                {
                    if (Files.IsLink(new DirectoryInfo(folder))) { result.Skip(); return; }
                    foreach (FileSystemInfo f in Files.Children(folder)) found.Add(f);
                });
                level = found;
            }
            // The deepest were found last. Not recursive, so a folder that kept something stays.
            for (int i = folders.Count - 1; i >= 0; i--)
                try { Directory.Delete(folders[i]); }
                catch (IOException e) { if (e.HResult != NotEmpty) result.Skip(); }
                catch (UnauthorizedAccessException) { result.Skip(); }
        }
        private const int NotEmpty = unchecked((int)0x80070091);

        private static void Remove(FileInfo file, CleanResult result, Action<ulong> gone)
        {
            try
            {
                ulong size = (ulong)file.Length;
                // Go marks every module read-only.
                if (file.IsReadOnly) file.IsReadOnly = false;
                file.Delete();
                result.Went(size);
                gone(size);
            }
            catch (IOException) { result.Skip(); }
            catch (UnauthorizedAccessException) { result.Skip(); }
        }
    }

    /// <summary>Something that goes to the Recycle Bin and no further: a project folder, a large file or a model.</summary>
    public sealed class DiskItem
    {
        public string Path, Name, Detail, Kind, Root;
        public ulong Bytes;
        public DateTime LastUsed;
        /// <summary>Every path that has to go for this one item. An Ollama model is several files.</summary>
        public List<string> Parts = new List<string>();
    }

    /// <summary>
    /// What on a whole drive is nobody's to tidy up: Windows, programs and games. On the
    /// main drive Boost only looks in your own folders. Another drive has no such folders,
    /// so there it looks everywhere except here.
    /// </summary>
    public static class WholeDrive
    {
        private static readonly HashSet<string> Never = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            "Windows", "Windows.old", "Program Files", "Program Files (x86)", "ProgramData", "Users", "$Recycle.Bin", "System Volume Information", "Recovery",
            "PerfLogs", "MSOCache",
            // Backups that Windows made. They are the way back.
            "WindowsImageBackup", "FileHistory", "WindowsApps", "WpSystem", "DeliveryOptimization", "Config.Msi",
            // Where shops keep games. A large file from there is part of a game.
            "steamapps", "SteamLibrary", "XboxGames", "Epic Games", "GOG Games", "Riot Games", "Battle.net", "EA Games", "Origin Games", "Ubisoft Game Launcher",
        };
        public static bool Skips(FileSystemInfo folder)
        {
            return folder.Name.StartsWith(".") || folder.Name.StartsWith("$") || Never.Contains(folder.Name) || (folder.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0;
        }
        /// <summary>A program lies beside its libraries, wherever somebody put it.</summary>
        public static bool IsProgram(IEnumerable<FileSystemInfo> inside)
        {
            return inside.Any(f => f is FileInfo && f.Name.EndsWith(".dll", StringComparison.OrdinalIgnoreCase));
        }
        /// <summary>The folders at the top of a drive that may hold projects.</summary>
        public static IEnumerable<string> Folders(string drive) { return Files.Folders(drive).Where(f => !Skips(f)).Select(f => f.FullName); }
    }

    public static class ProjectScan
    {
        private sealed class Rule { public string Folder, Label, Marker; public string[] Siblings; }
        private static readonly Rule[] Rules = {
            new Rule { Folder = "node_modules", Label = "node_modules", Siblings = new[] { "package.json" } },
            new Rule { Folder = "target", Label = "Rust target", Siblings = new[] { "Cargo.toml" } },
            new Rule { Folder = "build", Label = "Gradle build", Siblings = new[] { "build.gradle", "build.gradle.kts" } },
            new Rule { Folder = ".next", Label = "Next.js build", Siblings = new[] { "package.json" } },
            new Rule { Folder = ".nuxt", Label = "Nuxt build", Siblings = new[] { "package.json" } },
            // Proven by what is inside it.
            new Rule { Folder = ".venv", Label = "Python venv", Marker = "pyvenv.cfg" },
            new Rule { Folder = "venv", Label = "Python venv", Marker = "pyvenv.cfg" },
        };
        private static readonly string[] RootNames = { "Projects", "source", "dev", "code", "src", "repos", "workspace", "Developer", "git", "Documents\\GitHub" };
        private static readonly string[] PrivateFolders = { "Desktop", "Documents", "Downloads", "Music", "Pictures", "Videos", "AppData", "OneDrive" };
        public const int MaxDepth = 6;
        /// <summary>How much of a project is looked at for signs of life.</summary>
        public static int MaxLooked = 100000;

        /// <summary>A folder that merely has the right name could be anything. A manifest beside it is the proof.</summary>
        public static string Match(string folder)
        {
            string name = Path.GetFileName(folder), parent = Path.GetDirectoryName(folder);
            Rule rule = Rules.FirstOrDefault(r => string.Equals(r.Folder, name, StringComparison.OrdinalIgnoreCase));
            if (rule == null || parent == null) return null;
            bool proven = rule.Marker != null ? File.Exists(Path.Combine(folder, rule.Marker)) : rule.Siblings.Any(s => File.Exists(Path.Combine(parent, s)));
            return proven ? rule.Label : null;
        }

        public static List<string> Roots(string home)
        {
            var roots = RootNames.Select(n => Path.Combine(home, n)).Where(d => Directory.Exists(d) && !Files.IsLink(new DirectoryInfo(d))).ToList();
            string[] markers = { ".git", "package.json", "Cargo.toml", "pyproject.toml", "build.gradle" };
            roots.AddRange(Files.Folders(home).Where(f => !f.Name.StartsWith(".") && !PrivateFolders.Any(p => f.Name.StartsWith(p, StringComparison.OrdinalIgnoreCase))
                && Files.Children(f.FullName).Any(c => markers.Contains(c.Name))).Select(f => f.FullName));
            // One inside another would be walked, and counted, twice.
            roots = roots.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            return roots.Where(r => !roots.Any(o => Files.IsInside(r, o))).ToList();
        }

        /// <summary>
        /// Refuses folders that would make a scan wander: the home folder or anything
        /// around it, a whole drive, AppData, Windows and Program Files.
        /// </summary>
        public static bool IsAcceptableRoot(string path, string home)
        {
            string p = path.TrimEnd('\\'), h = home.TrimEnd('\\'), appData = Path.Combine(h, "AppData");
            if (p.Length < 4 || p.StartsWith("\\\\")) return false;
            if (p.Equals(h, StringComparison.OrdinalIgnoreCase) || Files.IsInside(h, p) || p.Equals(appData, StringComparison.OrdinalIgnoreCase) || Files.IsInside(p, appData)) return false;
            string top = p.Substring(3).Split('\\')[0].ToLowerInvariant();
            return !new[] { "windows", "program files", "program files (x86)", "programdata", "$recycle.bin", "users" }.Contains(top) || Files.IsInside(p, h);
        }

        /// <summary>The newest sign of life: any source file, or the git index that every commit and pull rewrites.</summary>
        public static DateTime LastActivity(string project, string root, string except)
        {
            DateTime newest = DateTime.MinValue;
            int seen = 0;
            var stack = new Stack<string>();
            stack.Push(project);
            while (stack.Count > 0 && seen < MaxLooked)
                foreach (FileSystemInfo f in Files.Children(stack.Pop()))
                {
                    seen++;
                    if (Files.IsLink(f)) continue;
                    if (f is DirectoryInfo)
                    {
                        if (!f.Name.StartsWith(".") && !string.Equals(f.FullName, except, StringComparison.OrdinalIgnoreCase) && Match(f.FullName) == null) stack.Push(f.FullName);
                    }
                    else if (f.LastWriteTimeUtc > newest) newest = f.LastWriteTimeUtc;
                }
            // Too big to look at all of it: nobody can say it is idle, so it is not called that.
            if (stack.Count > 0) return DateTime.UtcNow;
            // Upward, because in a monorepo the .git sits at the top while a package's
            // own files can go untouched for a year.
            for (string at = project; at != null && (Files.IsInside(at, root) || at.Equals(root, StringComparison.OrdinalIgnoreCase)); at = Path.GetDirectoryName(at))
            {
                string index = Path.Combine(at, ".git", "index");
                if (!File.Exists(index)) continue;
                DateTime d = File.GetLastWriteTimeUtc(index);
                return d > newest ? d : newest;
            }
            return newest;
        }

        /// <summary>A fresh install or a build in progress shows here even when the manifest is old.</summary>
        private static bool ChangedToday(string folder, DateTime utc)
        {
            DateTime cutoff = utc.AddDays(-1);
            return Directory.GetLastWriteTimeUtc(folder) > cutoff || Files.Children(folder).Take(5000).Any(f => f.LastWriteTimeUtc > cutoff);
        }

        /// <param name="onDrives">Those of the roots that are on another drive, where programs can lie anywhere.</param>
        public static List<DiskItem> Scan(IEnumerable<string> roots, int olderThanDays, DateTime utc, Func<bool> cancelled, ICollection<string> onDrives = null)
        {
            var found = new List<DiskItem>();
            foreach (string root in roots)
            {
                bool drive = onDrives != null && onDrives.Contains(root);
                int visited = 0;
                var stack = new Stack<KeyValuePair<string, int>>();
                stack.Push(new KeyValuePair<string, int>(root, 0));
                while (stack.Count > 0 && visited < 200000 && !cancelled())
                {
                    KeyValuePair<string, int> at = stack.Pop();
                    // An app built like a browser keeps a package.json and node_modules too, and they are the app.
                    if (drive && WholeDrive.IsProgram(Files.Children(at.Key))) continue;
                    foreach (DirectoryInfo f in Files.Folders(at.Key))
                    {
                        visited++;
                        if (drive && WholeDrive.Skips(f) && Match(f.FullName) == null) continue;
                        string kind = Match(f.FullName);
                        if (kind == null)
                        {
                            if (!f.Name.StartsWith(".") && f.Name != "node_modules" && at.Value + 1 < MaxDepth) stack.Push(new KeyValuePair<string, int>(f.FullName, at.Value + 1));
                            continue;
                        }
                        string project = Path.GetDirectoryName(f.FullName);
                        DateTime active = LastActivity(project, root, f.FullName);
                        if ((utc - active).TotalDays < olderThanDays || ChangedToday(f.FullName, utc)) continue;
                        ulong bytes = Files.Measure(f.FullName, cancelled).Bytes;
                        if (bytes == 0) continue;
                        found.Add(new DiskItem { Path = f.FullName, Name = Path.GetFileName(project), Kind = kind, Root = root, Bytes = bytes, LastUsed = active,
                            Detail = kind + ", untouched for " + Format.Ago(utc - active), Parts = { f.FullName } });
                    }
                }
            }
            return found.OrderByDescending(i => i.Bytes).ToList();
        }

        /// <summary>
        /// Everything decided again, right before it moves. The list may be minutes old,
        /// and a link can have replaced the folder or the project come back to life.
        /// Returns why not, or null when it may go.
        /// </summary>
        public static string Verify(DiskItem item, int olderThanDays, DateTime utc, Func<string, string> resolve)
        {
            if (!Directory.Exists(item.Path)) return "no longer there";
            string real = resolve(item.Path), root = resolve(item.Root);
            if (real == null || root == null || Files.IsLink(new DirectoryInfo(item.Path))) return "a link is involved";
            if (!Files.IsInside(real, root)) return "outside the folders being scanned";
            if (Match(item.Path) != item.Kind) return "its manifest is gone";
            if ((utc - LastActivity(Path.GetDirectoryName(item.Path), item.Root, item.Path)).TotalDays < olderThanDays || ChangedToday(item.Path, utc)) return "changed recently";
            return null;
        }
    }

    public static class LargeFileScan
    {
        /// <summary>Never listed: virtual disks and mail stores, which look like loose files and are somebody's whole system or mailbox.</summary>
        private static readonly HashSet<string> Never = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { ".vhdx", ".vhd", ".vmdk", ".vdi", ".pst", ".ost" };
        /// <summary>Offline, RecallOnOpen, RecallOnDataAccess: only in the cloud, so it takes no space here.</summary>
        private const int CloudOnly = 0x1000 | 0x40000 | 0x400000;

        /// <param name="drives">Whole drives to look through as well.</param>
        public static List<DiskItem> Scan(IEnumerable<string> roots, ulong minBytes, DateTime utc, Func<bool> cancelled, ICollection<string> drives = null)
        {
            var found = new List<DiskItem>();
            // One of your own folders can be on such a drive, and is not to be listed twice.
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            drives = drives ?? new string[0];
            foreach (string root in roots.Concat(drives).Where(Directory.Exists))
            {
                bool drive = drives.Contains(root);
                int visited = 0;
                var stack = new Stack<string>();
                stack.Push(root);
                while (stack.Count > 0 && visited < 400000 && !cancelled())
                {
                    string folder = stack.Pop();
                    IEnumerable<FileSystemInfo> inside = Files.Children(folder);
                    if (drive && folder != root && WholeDrive.IsProgram(inside)) continue;
                    foreach (FileSystemInfo f in inside)
                    {
                        visited++;
                        if (Files.IsLink(f) || f.Name.StartsWith(".") || f.Name == "node_modules" || (f.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0) continue;
                        var file = f as FileInfo;
                        if (file == null) { if (!drive || !WholeDrive.Skips(f)) stack.Push(f.FullName); continue; }
                        if (((int)f.Attributes & CloudOnly) != 0 || (ulong)file.Length < minBytes || Never.Contains(file.Extension) || (utc - file.LastWriteTimeUtc).TotalMinutes < 1) continue;
                        if (!seen.Add(file.FullName)) continue;
                        DateTime used = file.LastAccessTimeUtc > file.LastWriteTimeUtc ? file.LastAccessTimeUtc : file.LastWriteTimeUtc;
                        found.Add(new DiskItem { Path = file.FullName, Name = file.Name, Kind = "file", Root = root, Bytes = (ulong)file.Length, LastUsed = used,
                            Detail = Path.GetDirectoryName(file.FullName) + ", last used " + Format.Ago(utc - used) + " ago", Parts = { file.FullName } });
                    }
                }
            }
            return found.OrderByDescending(i => i.Bytes).Take(200).ToList();
        }

        public static string Verify(DiskItem item, DateTime utc, Func<string, string> resolve)
        {
            var f = new FileInfo(item.Path);
            if (!f.Exists) return "no longer there";
            string real = resolve(item.Path), root = resolve(item.Root);
            if (real == null || root == null || Files.IsLink(f)) return "a link is involved";
            if (!Files.IsInside(real, root)) return "outside the folders being scanned";
            return (ulong)f.Length != item.Bytes || (utc - f.LastWriteTimeUtc).TotalMinutes < 1 ? "changed since the scan" : null;
        }
    }

    public static class ModelScan
    {
        private static readonly Regex Digest = new Regex("\"digest\"\\s*:\\s*\"sha256:([0-9a-f]{64})\"");

        public static List<DiskItem> Scan(string home, DateTime utc, Func<bool> cancelled)
        {
            var found = new List<DiskItem>();
            Ollama(Path.Combine(home, @".ollama\models"), found);
            string hub = Path.Combine(home, @".cache\huggingface\hub");
            foreach (DirectoryInfo f in Files.Folders(hub))
            {
                string name = HuggingFaceName(f.Name);
                if (name != null) Folder(f.FullName, name, "Hugging Face", hub, found, cancelled);
            }
            foreach (string lm in new[] { @".lmstudio\models", @".cache\lm-studio\models" }.Select(p => Path.Combine(home, p)))
                foreach (DirectoryInfo publisher in Files.Folders(lm))
                    foreach (DirectoryInfo model in Files.Folders(publisher.FullName))
                        Folder(model.FullName, publisher.Name + "/" + model.Name, "LM Studio", lm, found, cancelled);
            // Under a minute old is probably still downloading.
            return found.Where(i => (utc - i.LastUsed).TotalMinutes >= 1).OrderByDescending(i => i.Bytes).ToList();
        }

        /// <summary>"models--org--name" is "org/name".</summary>
        public static string HuggingFaceName(string folder)
        {
            foreach (string prefix in new[] { "models--", "datasets--", "spaces--" })
                if (folder.StartsWith(prefix) && folder.Length > prefix.Length)
                {
                    string rest = folder.Substring(prefix.Length);
                    int i = rest.IndexOf("--", StringComparison.Ordinal);
                    return i <= 0 ? rest : rest.Substring(0, i) + "/" + rest.Substring(i + 2);
                }
            return null;
        }

        private static void Folder(string path, string name, string source, string root, List<DiskItem> into, Func<bool> cancelled)
        {
            Files.Size size = Files.Measure(path, cancelled);
            if (size.Bytes > 0) into.Add(new DiskItem { Path = path, Name = name, Kind = source, Root = root, Bytes = size.Bytes, LastUsed = size.Newest, Detail = source, Parts = { path } });
        }

        /// <summary>
        /// Ollama models share files, so each size is what removing that one frees: the
        /// blobs no other manifest names.
        /// </summary>
        private static void Ollama(string root, List<DiskItem> into)
        {
            string manifests = Path.Combine(root, "manifests"), blobs = Path.Combine(root, "blobs");
            var uses = new Dictionary<string, HashSet<string>>();
            var stack = new Stack<string>();
            stack.Push(manifests);
            while (stack.Count > 0)
            {
                // A manifest or folder that cannot be read, or a link, might name any
                // blob, so nothing can be called unshared and none of Ollama is listed.
                FileSystemInfo[] here;
                try { here = new DirectoryInfo(stack.Pop()).GetFileSystemInfos(); } catch (IOException) { return; } catch (UnauthorizedAccessException) { return; }
                foreach (FileSystemInfo f in here)
                {
                    if (Files.IsLink(f)) return;
                    if (f is DirectoryInfo) { stack.Push(f.FullName); continue; }
                    string text;
                    try { text = File.ReadAllText(f.FullName); } catch (IOException) { return; } catch (UnauthorizedAccessException) { return; }
                    var digests = new HashSet<string>(Digest.Matches(text).Cast<Match>().Select(m => m.Groups[1].Value));
                    if (digests.Count == 0) return;
                    uses[f.FullName] = digests;
                }
            }
            foreach (KeyValuePair<string, HashSet<string>> model in uses)
            {
                Func<string, bool> shared = d => uses.Count(u => u.Value.Contains(d)) > 1;
                var own = model.Value.Where(d => !shared(d)).Select(d => new FileInfo(Path.Combine(blobs, "sha256-" + d))).Where(f => f.Exists).ToList();
                string[] parts = model.Key.Substring(manifests.Length + 1).Split('\\');
                var item = new DiskItem
                {
                    Path = model.Key, Kind = "Ollama", Root = root, LastUsed = File.GetLastWriteTimeUtc(model.Key),
                    Name = parts.Length < 2 ? parts[0] : parts[parts.Length - 2] + ":" + parts[parts.Length - 1],
                    Bytes = (ulong)own.Sum(f => f.Length), Detail = model.Value.Any(shared) ? "Ollama, shares files with another model" : "Ollama",
                };
                // Manifest first: without it the blobs are only unused files, while the
                // other way round Ollama would list a model that cannot load.
                item.Parts.Add(model.Key);
                item.Parts.AddRange(own.Select(f => f.FullName).OrderBy(p => p));
                into.Add(item);
            }
        }

        /// <summary>A pull since the scan can have made a file shared, so it is worked out again and must come out the same.</summary>
        public static string Verify(DiskItem item, string home, DateTime utc, Func<string, string> resolve)
        {
            string root = resolve(item.Root), realHome = resolve(home);
            if (root == null || realHome == null || !Files.IsInside(root, realHome)) return "outside your home folder";
            DiskItem now = Scan(home, utc, () => false).FirstOrDefault(i => i.Path == item.Path);
            if (now == null || now.Bytes != item.Bytes || !now.Parts.SequenceEqual(item.Parts)) return "changed since the scan";
            return item.Parts.All(p => { string real = resolve(p); return real != null && Files.IsInside(real, root); }) ? null : "a link is involved";
        }
    }
}
