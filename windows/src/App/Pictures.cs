using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Boost
{
    /// <summary>
    /// Draws every screen with made-up figures: for the README without anyone's own
    /// apps in it, and as a test that each screen can be drawn at all.
    /// </summary>
    public static class Pictures
    {
        /// <summary>All of them, or only the named ones, so that several can be drawn side by side.</summary>
        public static int Draw(string folder, string[] only)
        {
            Directory.CreateDirectory(folder);
            new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            Look.Still = true;
            Engine e = Sample();
            Func<string, bool> wanted = name => only.Length == 0 || only.Contains(name);
            var w = new MainWindow(e) { WindowStartupLocation = WindowStartupLocation.Manual, Left = -8000, Top = 0, Width = 1180, Height = 800, ShowInTaskbar = false, ShowActivated = false };
            foreach (string name in new[] { "memory", "strays", "disk-overview", "disk-caches", "disk-projects", "disk-large", "disk-models", "disk-apps", "settings", "settings-look", "settings-free", "settings-cleaning", "settings-updates", "pro|battery" }.Where(wanted))
            {
                e.Updates.Pretend(name == "settings-updates" ? News.Ready : News.None, new Version(1, 0, 0));
                string[] at = name.Split('-');
                w.Open(at[0], at.Length > 1 ? at[1] : null);
                Save(w, Path.Combine(folder, name.Replace("pro|", "pro-") + ".png"));
            }
            foreach (Look.ThemeColors t in Look.Themes)
                foreach (bool dark in new[] { true, false })
                {
                    string name = (dark ? "dark-" : "light-") + t.Name.ToLowerInvariant();
                    if (!wanted(name)) continue;
                    Look.Theme = t; Look.Accent = t.Accent; Look.Dark = dark;
                    w.Build();
                    w.Open("memory");
                    Save(w, Path.Combine(folder, name + ".png"));
                }
            foreach (string name in new[] { "matte", "matte-simple" }.Where(wanted))
            {
                Look.Theme = Look.Themes[1]; Look.Accent = "Sky"; Look.Dark = Look.Matte = true;
                Look.Simple = name == "matte-simple";
                w.Build();
                w.Open("memory");
                Save(w, Path.Combine(folder, name + ".png"));
            }
            if (!wanted("panel")) return 0;
            Look.Theme = Look.Themes[0]; Look.Accent = "Mint"; Look.Dark = true; Look.Matte = Look.Simple = false;
            Window panel = Tray.Panel(e, w);
            panel.Left = -8000;
            panel.ShowActivated = false;
            panel.Show();
            Save(panel, Path.Combine(folder, "panel.png"));
            return 0;
        }
        private static void Save(Window w, string file)
        {
            w.Dispatcher.Invoke(DispatcherPriority.ApplicationIdle, new Action(() => { }));
            w.UpdateLayout();
            var content = (FrameworkElement)w.Content;
            var bitmap = new RenderTargetBitmap((int)(content.ActualWidth * 1.5), (int)(content.ActualHeight * 1.5), 144, 144, PixelFormats.Pbgra32);
            var back = new DrawingVisual();
            using (DrawingContext dc = back.RenderOpen()) dc.DrawRectangle(w.Background, null, new Rect(0, 0, content.ActualWidth, content.ActualHeight));
            bitmap.Render(back);
            bitmap.Render(content);
            var png = new PngBitmapEncoder();
            png.Frames.Add(BitmapFrame.Create(bitmap));
            using (FileStream f = File.Create(file)) png.Save(f);
        }

        public static Engine Sample()
        {
            const ulong MB = 1048576, GB = 1024 * MB;
            DateTime now = DateTime.UtcNow;
            var e = new Engine(true) { Processor = 0.12, Graphics = 0.09, DiskFree = 312 * GB, DiskTotal = 994 * GB, StraysChecked = true };
            e.Memory = new MemoryStats { Total = 16 * GB, Available = 6400 * MB, App = 5400 * MB, Kernel = 1900 * MB, Compressed = 1500 * MB, Cached = 4200 * MB, Free = 2200 * MB, PageFileUsed = 310 * MB, Commit = 13 * GB, CommitLimit = 24 * GB };
            int pid = 1000;
            Action<string, Category, int, ulong, double> app = (name, c, n, mb, cpu) => e.Items.Add(new AppItem { Id = name, Name = name, Path = "sample", Category = c, Bytes = mb * MB, Cpu = cpu, Members = Enumerable.Range(0, n).Select(x => new ProcessKey(pid++, 1)).ToList(), Windows = c == Category.App ? new List<IntPtr> { new IntPtr(1) } : new List<IntPtr>() });
            app("Browser", Category.App, 24, 2150, 5); app("Code Editor", Category.App, 11, 1480, 9); app("Team Chat", Category.App, 6, 640, 0); app("Music", Category.App, 4, 410, 3); app("Mail", Category.App, 2, 260, 0);
            app("Cloud Drive", Category.Background, 2, 180, 0); app("Password Manager", Category.Background, 3, 120, 0);
            e.Selected.Add("Team Chat");
            var random = new Random(4);
            for (int i = 24 * 60; i >= 0; i--) e.History.Record(now.AddMinutes(-i), 0.5 + 0.16 * Math.Sin(i / 190.0) + (i > 500 && i < 540 ? 0.2 : 0) + random.NextDouble() * 0.05);
            Func<StrayKind, string, string, int, int, ulong, Stray> stray = (k, name, project, id, hours, mb) => new Stray { Id = new ProcessKey(id, now.AddHours(-hours).ToFileTimeUtc()), Kind = k, Name = name, Command = name, Folder = @"C:\dev\" + project, Bytes = mb * MB, Members = new List<ProcessKey> { new ProcessKey(id, 1) } };
            e.StrayList = new List<Stray> { stray(StrayKind.DevServer, "node vite.js", "shop-frontend", 1, 3, 625), stray(StrayKind.DevServer, "python uvicorn", "notes-api", 2, 26, 246), stray(StrayKind.McpServer, "node server-filesystem", "notes-api", 3, 9, 184) };
            DiskState d = e.Disk;
            d.Scanned = true;
            d.Drives = new List<Drive> { new Drive { Root = @"C:\", Name = "Windows (C:)", Total = 994 * GB, Free = 312 * GB, IsMain = true }, new Drive { Root = @"D:\", Name = "Data (D:)", Total = 1863 * GB, Free = 640 * GB }, new Drive { Root = @"E:\", Name = "Games (E:)", Total = 931 * GB, Free = 118 * GB } };
            Dictionary<string, ulong> sizes = new Dictionary<string, ulong> { { "js", 6700 }, { "nuget", 7200 }, { "browsers", 3900 }, { "inside-apps", 2100 }, { "python", 5300 }, { "gradle", 4100 }, { "temp", 1800 }, { "trash", 2600 }, { "test-browsers", 1400 }, { "npx", 420 }, { "shaders", 610 } };
            d.Caches = DiskScan.Targets(@"C:\none").Where(t => sizes.ContainsKey(t.Id)).ToList();
            foreach (CleanupTarget t in d.Caches) t.Bytes = sizes[t.Id] * MB;
            CleanupTarget npx = d.Caches.First(t => t.Id == "npx");
            npx.HeldBytes = 96 * MB;
            npx.HeldBy = "node";
            Func<string, string, ulong, DiskItem> item = (name, detail, mb) => new DiskItem { Name = name, Path = name, Detail = detail, Kind = "", Bytes = mb * MB };
            d.Projects = new List<DiskItem> { item("renderer", "Rust target, untouched for 94 days", 6200), item("shop-frontend-old", "node_modules, untouched for 61 days", 1900), item("notes-api", "Python venv, untouched for 45 days", 1200) };
            d.Large = new List<DiskItem> { item("Holiday 4K.mov", @"C:\Users\you\Videos, last used 210 days ago", 14600), item("ubuntu-26.04-desktop.iso", @"C:\Users\you\Downloads, last used 80 days ago", 6100), item("dataset.zip", @"C:\Users\you\Downloads, last used 33 days ago", 4400) };
            d.Models = new List<DiskItem> { item("llama3.3:70b", "Ollama", 42500), item("qwen3:14b", "Ollama", 9300), item("gemma3:12b", "Ollama, shares files with another model", 8100) };
            d.Apps = new List<Installed> { new Installed { Id = "a", Name = "Code Editor", Publisher = "Example Software", Bytes = 5400 * MB }, new Installed { Id = "b", Name = "Photo Studio", Publisher = "Example Imaging", Bytes = 3100 * MB }, new Installed { Id = "c", Name = "Team Chat", Publisher = "Example Chat", Bytes = 640 * MB } };
            d.Log.Add(new Cleaned { What = "shop-frontend-old, node_modules", When = now.AddDays(-3), Bytes = 2300 * MB, ToBin = true });
            d.Log.Add(new Cleaned { What = "Browser caches", When = now.AddDays(-1), Bytes = 3100 * MB });
            d.Log.Add(new Cleaned { What = "npm, Yarn, pnpm and Bun caches", When = now.AddHours(-5), Bytes = 5200 * MB });
            e.Settings.Set("removed", (8300 * MB).ToString());
            e.Diagnose();
            return e;
        }
    }
}
