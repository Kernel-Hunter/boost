using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Boost
{
    /// <summary>The first screen: how full memory is, with what, and everything that runs.</summary>
    public sealed partial class MainWindow
    {
        private TimeSpan range = TimeSpan.FromHours(24);
        private string sort = "Memory";
        private bool rising;
        private readonly HashSet<Category> folded = new HashSet<Category>();

        /// <summary>What memory is made of, in the colours of the Mac app. Two are never the same, whatever the accent is.</summary>
        internal static KeyValuePair<string, KeyValuePair<double, Brush>>[] Slices(MemoryStats m)
        {
            Func<string, ulong, Brush, KeyValuePair<string, KeyValuePair<double, Brush>>> part = (n, v, b) => new KeyValuePair<string, KeyValuePair<double, Brush>>(n, new KeyValuePair<double, Brush>(v, b));
            string a = Look.Accent;
            return new[] { part("Apps", m.App, Look.NamedFill(a, 1)), part("Windows", m.Kernel, Look.NamedFill(a == "Sky" ? "Mint" : "Sky", 1)), part("Squeezed", m.Compressed, Look.NamedFill(a == "Amber" ? "Coral" : "Amber", 1)),
                part("Cached", m.Cached, Look.NamedFill(a == "Violet" ? "Rose" : "Violet", 0.75)), part("Free", m.Free, Look.Tint(0.10)), part("Other", m.Other, Look.Tint(0.28)) };
        }

        private static UniformGrid Side(double gap, params FrameworkElement[] cards)
        {
            var g = new UniformGrid { Rows = 1, Margin = new Thickness(0, 0, -gap, 0) };
            foreach (FrameworkElement c in cards) { c.Margin = new Thickness(0, 0, gap, 0); g.Children.Add(c); }
            return g;
        }
        private static Meterbar MiniMeter() { return new Meterbar(Look.NamedFill(Look.Accent, 1)) { Width = 46, Track = Look.Tint(0.14), Margin = new Thickness(0, 0, 0, 4) }; }

        /// <summary>One figure, what it is, and one line that shows how full. The simple view has it in place of all charts.</summary>
        private static Glass SimpleFigure(out TextBlock value, out TextBlock about, out Meterbar bar)
        {
            value = UI.Heavy(UI.Text("", 40));
            about = UI.Text("", 14, Look.Quiet);
            value.VerticalAlignment = about.VerticalAlignment = VerticalAlignment.Bottom;
            about.Margin = new Thickness(10, 0, 0, 7);
            bar = new Meterbar(Look.NamedFill(Look.Accent, 1), 8);
            return UI.Card(UI.Stack(12, UI.Columns(new double[] { 0, -1 }, value, about), bar), 20);
        }

        private void MemoryPage()
        {
            held = running != null && (running.IsMouseOver || running.IsKeyboardFocusWithin) ? ordered : null;
            rows.Clear();
            heads.Clear();
            ordered = null;
            TextBlock status;
            var dot = new Ellipse { Width = 6, Height = 6, VerticalAlignment = VerticalAlignment.Center };
            TextBlock headline = UI.Medium(UI.Text("", 11.5));
            Glass verdict = UI.Capsule(UI.Row(7, dot, headline), 26, new Thickness(11, 0, 12, 1));
            Key help = null;
            help = UI.Dot(Sign.Help, "How Free Memory works", () => Bubble(help, UI.Stack(8, UI.Text("How Free Memory works", 12, null, true), UI.Wrapped(
                "It asks programs that have been idle to hand back memory they are not using. Nothing is closed and no file is touched.\n\nA program takes back what it needs when you use it again, so its first moment can be slower.\n\nThe app in front, anything busy or paused, what you keep and Windows itself are left alone, and Boost stops as soon as Windows starts writing memory to the disk.", 12, Look.Quiet)), 300));
            Grid head = Header("Memory", "", Look.Simple ? null : UI.Row(8, verdict, help), out status);

            var findings = new StackPanel();
            string shown = null;
            Action figures;
            var parts = new List<UIElement> { head };
            if (Look.Simple)
            {
                TextBlock value, about;
                Meterbar bar;
                parts.Add(SimpleFigure(out value, out about, out bar));
                figures = () =>
                {
                    value.Text = Percent(engine.Memory.Pressure);
                    about.Text = Format.Bytes(engine.Memory.Used) + " of " + Format.Whole(engine.Memory.Total) + " in use";
                    bar.Set(engine.Memory.Pressure, Look.NamedFill(LevelColor(engine), 1));
                };
            }
            else
            {
                UIElement cards, charts;
                figures = Cards(out cards) + Charts(out charts);
                parts.Add(cards);
                parts.Add(charts);
            }
            // While looking for an app, the answers are what counts.
            var above = parts.Skip(1).Cast<FrameworkElement>().ToList();
            parts.Add(findings);
            FrameworkElement first = Welcome();
            if (first != null) { parts.Add(first); above.Add(first); }
            FrameworkElement reports = AboutReports();
            if (reports != null) { parts.Add(reports); above.Add(reports); }

            TextBlock pausedCount = UI.Medium(UI.Text("", 11, Look.Named("Amber")));
            var pausedPill = new Border { Child = pausedCount, Padding = new Thickness(9, 3, 9, 4), CornerRadius = new CornerRadius(Look.Matte ? 5 : 11), Background = Look.Contrast() != null ? null : Look.NamedFill("Amber", 0.14), Margin = new Thickness(0, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center };
            Grid listHead = UI.Columns(new double[] { -1, 0, 0 }, UI.Stack(0, UI.Heavy(UI.Text("Running now", 14)), UI.Text("Tick what you want to pause or close", 11, Look.Quiet)), pausedPill, Sorting());
            listHead.Margin = new Thickness(16, 12, 14, 11);
            StackPanel list = running = new StackPanel();
            parts.Add(new Glass { Child = UI.Stack(0, listHead, list), Radius = Look.Large, Cover = 0.55, Padding = new Thickness(0, 0, 0, 6) });

            TextBlock chosen = UI.Medium(UI.Text("", 12)), hint = UI.Text("Pausing is reversible. Closing is not.", 10, Look.Quiet);
            Key pause = UI.Pill(Sign.Pause, "Pause", () => engine.Pause(engine.Ticked));
            // Two, so that the word says whether it is about the ticked ones or all of them.
            Key resume = UI.Pill(Sign.Play, "Resume", () => engine.Resume(engine.Ticked)), resumeAll = UI.Pill(Sign.Play, "Resume All", () => engine.Resume(engine.Items));
            Key close = UI.Pill(Sign.Close, "Close", () => ConfirmClose(engine.Ticked, false));
            Key more = null;
            more = UI.Dot(Sign.More, "More", () => UI.Drop(more, MoreActions()), 31, 14);
            Grid actions = UI.Columns(new double[] { -1, 0 }, UI.Stack(0, chosen, hint), UI.Row(8, resume, resumeAll, pause, close, more));

            SetPage(UI.Stack(12, parts.ToArray()), actions);

            update = () =>
            {
                MemoryStats m = engine.Memory;
                status.Text = m.StatusText;
                status.Foreground = m.Level == MemoryLevel.Easy ? Look.Quiet : Look.Named(LevelColor(engine));
                headline.Text = Diagnosis.Headline(engine.Findings);
                dot.Fill = engine.Findings.Any(f => f.Serious) ? Look.NamedFill("Coral", 1) : engine.Findings.Count > 0 ? Look.NamedFill("Amber", 1) : Look.NamedFill(Look.Accent, 1);
                figures();
                foreach (FrameworkElement e in above) e.Visibility = search.Length > 0 ? Visibility.Collapsed : Visibility.Visible;
                string now = search.Length > 0 ? "" : string.Join("|", engine.Findings.Select(f => f.Title + f.Detail)) + engine.Busy;
                if (now != shown) { shown = now; FillFindings(findings); }
                FillList(list);
                List<AppItem> ticked = engine.Ticked;
                chosen.Text = ticked.Count == 0 ? "Nothing selected" : ticked.Count + " selected · " + Format.Bytes(DiskState.Sum(ticked.Select(i => i.Bytes)));
                bool free = engine.Busy == null;
                pause.IsEnabled = free && ticked.Any(i => !engine.IsPaused(i));
                close.IsEnabled = free && ticked.Count > 0;
                bool some = ticked.Any(engine.IsPaused);
                resume.Visibility = some ? Visibility.Visible : Visibility.Collapsed;
                resumeAll.Visibility = !some && engine.AnyPaused ? Visibility.Visible : Visibility.Collapsed;
                int still = engine.Items.Count(engine.IsPaused);
                pausedCount.Text = still + " paused";
                pausedPill.Visibility = still > 0 ? Visibility.Visible : Visibility.Collapsed;
            };
        }

        internal List<UI.Item> MoreActions()
        {
            bool some = engine.Busy == null && engine.Ticked.Count > 0;
            return new List<UI.Item> { new UI.Item("Force Quit Selected…", some ? () => ConfirmClose(engine.Ticked, true) : (Action)null, Sign.CloseRound), null,
                new UI.Item("Refresh Now", () => { engine.Refresh(); engine.CheckStrays(); }, Sign.Refresh), new UI.Item("Settings…", () => Show("settings"), Sign.Settings) };
        }

        /// <summary>The five figures.</summary>
        private Action Cards(out UIElement shown)
        {
            var bars = new MiniBars(Look.Paper);
            var grid = new DotGrid(Brushes.Black);
            Meterbar cpuBar = MiniMeter(), gpuBar = MiniMeter();
            var use = new StatCard(Sign.Memory, "Memory in use", bars, Face.Ink);
            var cpu = new StatCard(Sign.Chip, "Processor", cpuBar);
            var gpu = new StatCard(Sign.Monitor, "Graphics", gpuBar);
            var full = new StatCard(Sign.Gauge, "Memory full", grid, Face.Accent);
            var disk = new StatCard(Sign.Disk, "Disk used");
            shown = Side(12, use, cpu, gpu, full, disk);
            return () =>
            {
                MemoryStats m = engine.Memory;
                use.Set(Format.Short(m.Used), "", "of " + Format.Whole(m.Total));
                double[] last = engine.History.Points(TimeSpan.FromHours(2), DateTime.UtcNow, 7).Select(p => Math.Max(0, p) / 100.0).ToArray();
                bars.Set(last.Any(p => p > 0) ? last : new double[0]);
                cpu.Set(Percent(engine.Processor), "", Environment.ProcessorCount + " threads");
                cpuBar.Set(Math.Max(0.06, engine.Processor));
                gpu.Set(engine.Graphics == null ? "–" : Percent(engine.Graphics.Value), "", engine.Graphics == null ? "Not measured" : "In use");
                gpuBar.Set(Math.Max(0.06, engine.Graphics ?? 0));
                full.Set(Percent(m.Pressure), "of memory used", m.Level == MemoryLevel.Easy ? "Normal" : m.Level == MemoryLevel.Busy ? "Getting tight" : "Out of room");
                grid.Set(m.Pressure);
                disk.Set(Format.Whole(engine.DiskTotal - engine.DiskFree), "of " + Format.Whole(engine.DiskTotal), Format.Whole(engine.DiskFree) + " free");
            };
        }

        /// <summary>Memory over time, what fills it, and the five biggest apps.</summary>
        private Action Charts(out UIElement shown)
        {
            TextBlock peak = UI.Text(""), paging = UI.Text(""), note = UI.Text("Squeezed memory included");
            int[] hours = { 2, 24, 168 };
            Border ranges = Segmented("Trend", new[] { "2h", "24h", "7d" }, Array.IndexOf(hours, (int)range.TotalHours), i => { range = TimeSpan.FromHours(hours[i]); Show(tab); }, 34);
            var trend = new Trend();
            Func<Grid, UIElement, string, Glass> panel = (head, body, tint) =>
            {
                var g = new Grid();
                g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                g.RowDefinitions.Add(new RowDefinition());
                g.Children.Add(head);
                ((FrameworkElement)body).Margin = new Thickness(0, 10, 0, 0);
                Grid.SetRow(body, 1);
                g.Children.Add(body);
                return new Glass { Child = g, Padding = new Thickness(14), Radius = Look.Tile, Tint = tint, Height = 236 };
            };
            Glass one = panel(UI.Head(Sign.Pulse, "Trend", peak, ranges), trend, Look.Accent);

            var donut = new Donut { Width = 94, Height = 94, VerticalAlignment = VerticalAlignment.Center };
            TextBlock total = UI.At(UI.Figure("", 20, null, true), HorizontalAlignment.Center);
            StackPanel middle = UI.Stack(-3, total, UI.At(UI.Text("GB total", 10, Look.Quiet), HorizontalAlignment.Center));
            middle.VerticalAlignment = VerticalAlignment.Center;
            var ring = new Grid();
            ring.Children.Add(donut);
            ring.Children.Add(middle);
            var legend = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            var values = new List<TextBlock>();
            foreach (var p in Slices(engine.Memory))
            {
                TextBlock v = UI.Figure("", 11, null, true);
                values.Add(v);
                Grid line = UI.Columns(new double[] { 12, -1, 0 }, new Ellipse { Width = 6, Height = 6, Fill = p.Value.Value, HorizontalAlignment = HorizontalAlignment.Left }, UI.Text(p.Key, 11, Look.Quiet), v);
                line.Height = 26;
                legend.Children.Add(line);
            }
            Glass two = panel(UI.Head(Sign.Pie, "What fills it", paging), UI.Columns(new double[] { 108, -1 }, UI.At(ring, HorizontalAlignment.Left), legend), null);

            var biggest = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            Glass three = panel(UI.Head(Sign.Layers, "Biggest apps", note), biggest, null);
            var all = new Grid();
            all.ColumnDefinitions.Add(new ColumnDefinition { MinWidth = 236 });
            all.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(258) });
            all.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 342 });
            two.Margin = three.Margin = new Thickness(12, 0, 0, 0);
            Glass[] three3 = { one, two, three };
            for (int i = 0; i < 3; i++) { Grid.SetColumn(three3[i], i); all.Children.Add(three3[i]); }
            shown = all;
            var lines = new Dictionary<string, KeyValuePair<Meterbar, TextBlock>>();
            string listed = null;
            return () =>
            {
                int[] points = engine.History.Points(range, DateTime.UtcNow, 24);
                trend.Set(points, range.TotalHours == 168 ? "7 days ago" : range.TotalHours + " hours ago");
                // The history has one reading a minute, and a new high counts at once.
                peak.Text = points.Max() < 0 ? "Starts filling now" : "Peak " + Math.Max(points.Max(), (int)Math.Round(engine.Memory.Pressure * 100)) + "%";
                var parts = Slices(engine.Memory);
                donut.Set(parts.Select(p => p.Value));
                total.Text = Math.Round(engine.Memory.Total / 1073741824.0).ToString("0");
                for (int i = 0; i < parts.Length; i++) values[i].Text = (parts[i].Value.Key / 1073741824.0).ToString("0.0", CultureInfo.InvariantCulture);
                paging.Text = engine.Memory.PageFileUsed == 0 ? "Nothing in the page file" : Format.Short(engine.Memory.PageFileUsed) + " in the page file";
                var top = engine.Items.Where(i => i.Category != Category.System).OrderByDescending(i => i.Bytes).Take(5).ToList();
                string now = string.Join("|", top.Select(i => i.Id));
                if (now != listed)
                {
                    listed = now;
                    biggest.Children.Clear();
                    lines.Clear();
                    foreach (AppItem i in top)
                    {
                        var bar = new Meterbar(i == top[0] ? Look.NamedFill(Look.PeakName, 1) : Look.NamedFill(Look.Accent, 1), 7) { Radius = 3, Margin = new Thickness(8, 0, 6, 0) };
                        TextBlock size = UI.At(UI.Figure("", 11, null, true), HorizontalAlignment.Right);
                        Grid line = UI.Columns(new double[] { 28, -0.9, -1, 62 }, UI.At(AppImage(i, 20), HorizontalAlignment.Left), UI.Text(i.Name, 12, null, true), bar, size);
                        line.Height = 32;
                        biggest.Children.Add(line);
                        lines[i.Id] = new KeyValuePair<Meterbar, TextBlock>(bar, size);
                    }
                }
                foreach (AppItem i in top)
                {
                    lines[i.Id].Key.Set((double)i.Bytes / Math.Max(1, top[0].Bytes));
                    lines[i.Id].Value.Text = Format.Bytes(i.Bytes);
                }
            };
        }

        /// <summary>Shown until it is put away: what the main button does, and that the rest is a choice.</summary>
        /// <summary>Said before the first report is sent, whichever look is chosen, and there until somebody answers.</summary>
        private FrameworkElement AboutReports()
        {
            if (engine.Sample || engine.Settings.On("reportsSeen")) return null;
            Action<bool> answer = on => { engine.ToldAboutReports(); engine.Reporting = on; engine.Settings.Set("reportsSeen", true); Show(tab); };
            StackPanel words = UI.Stack(8, UI.Text("Boost now reports its own faults", 13, null, true),
                UI.Wrapped("After a crash, a freeze or a figure that cannot be true, it sends what broke, its version, your Windows version, and how much memory and how many processors this PC has. Never your name, files or apps. You can change this in Settings, General.", 12, Look.Quiet),
                UI.Row(8, UI.Pill(null, "Got it", () => answer(true), false, 24), UI.Pill(null, "Turn it off", () => answer(false), false, 24)));
            var card = new Border { Child = words, Padding = new Thickness(16, 13, 16, 14), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Card, BorderBrush = Look.Tint(0.12), BorderThickness = new Thickness(1) };
            // Really on screen, and not only drawn for a window that is closed.
            card.Loaded += delegate { if (card.IsVisible) engine.ToldAboutReports(); };
            card.IsVisibleChanged += delegate { if (card.IsVisible) engine.ToldAboutReports(); };
            return card;
        }

        private FrameworkElement Welcome()
        {
            if (Look.Simple || engine.Settings.Get("welcomed", engine.Sample ? "1" : "0") == "1") return null;
            Func<string, string, TextBlock> line = (bold, rest) =>
            {
                TextBlock t = UI.Wrapped("", 12, Look.Quiet);
                t.Inlines.Add(new System.Windows.Documents.Run(bold) { FontWeight = FontWeights.SemiBold, Foreground = Look.Ink });
                t.Inlines.Add(rest);
                return t;
            };
            StackPanel words = UI.Stack(5, UI.Text("Two things worth knowing", 13, null, true),
                line("Free Memory", " is the main action. It hands back memory that idle programs are not using, and closes nothing."),
                line("Pause", " and "), UI.At(UI.Pill(null, "Got it", () => { engine.Settings.Set("welcomed", true); Show(tab); }, false, 24), HorizontalAlignment.Left));
            var second = (TextBlock)words.Children[2];
            second.Inlines.Add(new System.Windows.Documents.Run("Close") { FontWeight = FontWeights.SemiBold, Foreground = Look.Ink });
            second.Inlines.Add(" are there when you want them. Pausing can be undone, and closing quits the app. Boost never does either by itself.");
            return new Border { Child = words, Padding = new Thickness(16, 13, 16, 14), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Contrast() != null ? Look.Card : Look.NamedFill(Look.Accent, 0.08), BorderBrush = Look.NamedFill(Look.Accent, 0.2), BorderThickness = new Thickness(1) };
        }

        /// <summary>Why the PC may be slow, with a way to mend each cause.</summary>
        private void FillFindings(StackPanel into)
        {
            into.Children.Clear();
            into.Margin = new Thickness(0, search.Length > 0 || engine.Findings.Count == 0 ? 0 : 12, 0, 0);
            if (search.Length > 0 || engine.Findings.Count == 0) return;
            bool serious = engine.Findings[0].Serious;
            string color = serious ? (engine.Memory.Level == MemoryLevel.Tight ? "Coral" : "Amber") : Look.Accent;
            var all = new List<UIElement>();
            TextBlock headline = UI.Wrapped(Diagnosis.Headline(engine.Findings), 15, null, true);
            headline.Margin = new Thickness(10, 0, 0, 0);
            all.Add(UI.Columns(new double[] { 0, -1 }, UI.Tile(serious ? Sign.Exclaim : Sign.Check, 11, Look.Named(color), Look.Contrast() != null ? null : Look.NamedFill(color, 0.16), 26, 13), headline));
            foreach (Finding f in engine.Findings)
            {
                Finding found = f;
                // The headline already says what the leading cause is.
                bool leads = f == engine.Findings[0] && serious;
                AppItem app = engine.Items.FirstOrDefault(i => i.Id == f.AppId);
                string name = app == null ? "" : app.Name.Length <= 24 ? " " + app.Name : " " + app.Name.Substring(0, 23).TrimEnd() + "…";
                string label = f.Fix == Fix.Close ? "Close" + name : f.Fix == Fix.Pause ? "Pause" + name : f.Fix == Fix.Strays ? "Review" : f.Fix == Fix.Disk ? "Make Room" : "Free Memory";
                Key b = UI.Pill(null, label, () => engine.Apply(found, where => Show(where), a => ConfirmClose(new List<AppItem> { a }, false)), false, 24);
                AutomationProperties.SetName(b, label + ": " + f.Title);
                UI.Id(b, "finding|" + f.Fix + "|" + f.AppId);
                b.ToolTip = f.Fix == Fix.Close ? "Asks it to close, so it can still offer to save your work" : f.Fix == Fix.Pause ? "Freezes it at zero CPU and keeps its state. Resume any time." : f.Fix == Fix.Strays ? "Shows them. Nothing is quit until you pick it." : f.Fix == Fix.Disk ? "Shows what can safely go" : "Reclaims idle memory without closing anything";
                b.IsEnabled = engine.Busy == null;
                b.Margin = new Thickness(12, 0, 0, 0);
                string sign = f.Fix == Fix.Close || f.Fix == Fix.FreeMemory ? Sign.Memory : f.Fix == Fix.Pause ? Sign.Chip : f.Fix == Fix.Strays ? Sign.Moon : Sign.Disk;
                StackPanel words = UI.Stack(1, leads ? null : UI.Medium(UI.Wrapped(f.Title, 12)), UI.Wrapped(f.Detail, 11, Look.Quiet));
                words.Margin = new Thickness(10, 0, 0, 0);
                all.Add(UI.Columns(new double[] { 26, -1, 0 }, leads ? null : UI.At(UI.Icon(sign, 12, Look.Quiet), HorizontalAlignment.Center), words, b));
            }
            Glass card = UI.Card(UI.Stack(10, all.ToArray()), 0);
            card.Padding = new Thickness(16, 14, 16, 14);
            into.Children.Add(card);
        }

        /// <summary>What the list goes by, and which way round.</summary>
        private FrameworkElement Sorting()
        {
            Key by = null;
            string sign = sort == "Memory" ? Sign.Memory : sort == "Processor" ? Sign.Chip : Sign.Apps;
            by = UI.Press(UI.Row(6, UI.Icon(sign, 11.5), UI.Medium(UI.Text(sort == "Processor" ? "CPU" : sort, 12)), UI.Icon(Sign.Open, 8, null, 2.8)), "Sort by", () => UI.Drop(by, SortChoices()), 8);
            AutomationProperties.SetHelpText(by, sort);
            by.Height = 26;
            by.Padding = new Thickness(10, 0, 8, 1);
            Key way = UI.Dot(rising ? Sign.Up : Sign.Down, rising ? "Ascending" : "Descending", () => { rising = !rising; ordered = null; held = null; Show(tab); }, 26, 10);
            UI.Id(way, "sort|way");
            return UI.Capsule(UI.Row(0, by, way), 28, new Thickness(2, 0, 2, 0));
        }
        internal List<UI.Item> SortChoices()
        {
            var all = new List<UI.Item>();
            foreach (string s in new[] { "Memory", "Processor", "Name" })
            {
                string to = s;
                all.Add(new UI.Item(s == "Processor" ? "CPU" : s, () => { sort = to; rising = false; Show(tab); }, s == "Memory" ? Sign.Memory : s == "Processor" ? Sign.Chip : Sign.Apps, sort == s));
            }
            all.Add(null);
            all.Add(new UI.Item("Show what belongs to Windows", () => { engine.Settings.Set("showSystem", !engine.Settings.On("showSystem")); Show(tab); }, null, engine.Settings.On("showSystem")));
            return all;
        }

        internal static FrameworkElement AppImage(AppItem i, double size) { return AppImage(i.Path == "sample" ? null : AppIcons.For(i.Path), i.Name, size); }
        internal static FrameworkElement AppImage(ImageSource source, string name, double size)
        {
            if (source != null)
            {
                var image = new Image { Source = source, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
                RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                return image;
            }
            var letter = new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size / 4), Background = Look.NamedFill(new[] { "Sky", "Violet", "Coral", "Mint", "Amber", "Rose" }[name.Sum(c => c) % 6], 1), VerticalAlignment = VerticalAlignment.Center };
            letter.Child = UI.At(UI.Text(name.Substring(0, 1).ToUpperInvariant(), size * 0.5, Brushes.Black, true), HorizontalAlignment.Center);
            return letter;
        }

        private sealed class RunningRow { public Border Root; public Tick Check; public TextBlock Detail, Cpu, Size; public StackPanel Tags; public Meterbar Bar; public Key Pause, Close, Pin; public string Told; }
        private sealed class ListHead { public Tick All; public TextBlock Sum; }
        private readonly Dictionary<string, RunningRow> rows = new Dictionary<string, RunningRow>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<Category, ListHead> heads = new Dictionary<Category, ListHead>();
        private StackPanel running;
        /// <summary>The order of the rows as drawn, and the one to keep when the screen is drawn anew under the pointer.</summary>
        private string ordered, held;

        private void FillList(StackPanel list)
        {
            IEnumerable<AppItem> wanted = engine.Items.Where(i => (i.Category != Category.System || engine.Settings.On("showSystem")) && i.Name.IndexOf(search, StringComparison.CurrentCultureIgnoreCase) >= 0);
            Comparison<AppItem> by = (a, b) => sort == "Name" ? StringComparer.CurrentCultureIgnoreCase.Compare(a.Name, b.Name) : sort == "Processor" ? b.Cpu.CompareTo(a.Cpu) : b.Bytes.CompareTo(a.Bytes);
            List<AppItem> items = wanted.OrderBy(i => i.Category).ThenBy(i => i, Comparer<AppItem>.Create((a, b) => rising ? by(b, a) : by(a, b))).ToList();
            // Rows do not change places under the pointer, or a click would land on
            // another app than the one it was meant for. The same while the keyboard is
            // among them. New ones go to the end.
            string keep = held ?? (ordered != null && (list.IsMouseOver || list.IsKeyboardFocusWithin) ? ordered : null);
            held = null;
            if (keep != null)
            {
                List<string> now = keep.Split('|').ToList();
                items = items.Select(i => new { Item = i, At = now.IndexOf((int)i.Category + i.Id) }).OrderBy(x => x.Item.Category).ThenBy(x => x.At < 0 ? int.MaxValue : x.At).Select(x => x.Item).ToList();
            }
            string order = string.Join("|", items.Select(i => (int)i.Category + i.Id));
            if (order != ordered)
            {
                ordered = order;
                var within = list.IsKeyboardFocusWithin ? Keyboard.FocusedElement as FrameworkElement : null;
                list.Children.Clear();
                foreach (IGrouping<Category, AppItem> group in items.GroupBy(i => i.Category))
                {
                    list.Children.Add(SectionHead(group.Key));
                    // An app someone looks for is shown, folded away or not.
                    if (folded.Contains(group.Key) && search.Length == 0) continue;
                    foreach (AppItem i in group)
                    {
                        RunningRow row;
                        if (!rows.TryGetValue((int)i.Category + i.Id, out row)) rows[(int)i.Category + i.Id] = row = MakeRow(i);
                        list.Children.Add(row.Root);
                    }
                }
                if (items.Count == 0)
                {
                    StackPanel none = search.Length == 0 ? UI.Stack(0, UI.Text("Reading…", 13, Look.Quiet)) : UI.Stack(10, UI.At(UI.Text("No matches for “" + search + "”", 13, Look.Quiet), HorizontalAlignment.Center), UI.At(UI.Pill(null, "Clear the filter", () => box.Text = "", false, 24), HorizontalAlignment.Center));
                    none.Margin = new Thickness(16, 22, 16, 22);
                    none.HorizontalAlignment = HorizontalAlignment.Center;
                    list.Children.Add(none);
                }
                // Taking the rows out took the focus from the one that had it.
                if (within != null && list.IsAncestorOf(within)) within.Focus();
            }
            foreach (IGrouping<Category, AppItem> group in items.GroupBy(i => i.Category))
            {
                ListHead h;
                if (!heads.TryGetValue(group.Key, out h)) continue;
                h.Sum.Text = group.Count() + " · " + Format.Bytes(DiskState.Sum(group.Select(i => i.Bytes)));
                List<AppItem> can = group.Where(engine.CanTouch).ToList();
                h.All.IsChecked = can.Count > 0 && can.All(i => engine.Selected.Contains(i.Id));
                h.All.IsEnabled = can.Count > 0;
            }
            ulong most = items.Where(i => i.Category != Category.System).Select(i => i.Bytes).DefaultIfEmpty(1UL).Max();
            foreach (AppItem i in items)
            {
                RunningRow r;
                if (!rows.TryGetValue((int)i.Category + i.Id, out r)) continue;
                bool paused = engine.IsPaused(i), can = engine.CanTouch(i), kept = engine.IsKept(i), own = i.Category != Category.System && !kept && Guard.IsProtected(i.Id);
                r.Check.IsChecked = engine.Selected.Contains(i.Id);
                r.Check.IsEnabled = can;
                r.Detail.Text = Format.Count(i.Members.Count, "process", "processes") + (i.Suspended && !paused ? ", put to sleep by Windows" : "");
                double share = i.Cpu / Environment.ProcessorCount;
                r.Cpu.Text = share < (Look.Simple ? 20 : 0.1) ? "" : share.ToString(share < 9.95 ? "0.0" : "0", CultureInfo.InvariantCulture) + "% CPU";
                r.Cpu.Foreground = i.Cpu > 80 ? Look.Named("Amber") : Look.Quiet;
                r.Size.Text = Format.Bytes(i.Bytes);
                r.Bar.Set((double)i.Bytes / Math.Max(1, most));
                string state = paused + "|" + kept + "|" + own;
                if (state == r.Told) continue;
                r.Told = state;
                r.Tags.Children.Clear();
                bool forced = Look.Contrast() != null;
                if (paused) r.Tags.Children.Add(UI.Tag("Paused", Look.Named("Amber"), forced ? null : Look.NamedFill("Amber", 0.16)));
                if (own) r.Tags.Children.Add(UI.Tag("Protected", Look.Quiet, Look.Tint(0.10)));
                if (kept) r.Tags.Children.Add(UI.Tag("Kept", Look.Brand, forced ? null : Look.NamedFill(Look.Accent, 0.16)));
                ((UIElement)r.Root.Child).Opacity = paused ? 0.62 : 1;
                bool system = i.Category == Category.System;
                r.Pause.Content = UI.Icon(paused ? Sign.Play : Sign.Pause, 11, Look.Quiet);
                r.Pause.ToolTip = paused ? "Resume" : "Pause";
                AutomationProperties.SetName(r.Pause, (paused ? "Resume " : "Pause ") + i.Name);
                r.Pause.Visibility = r.Close.Visibility = can ? Visibility.Visible : Visibility.Collapsed;
                r.Pin.Visibility = system || own ? Visibility.Collapsed : Visibility.Visible;
            }
        }

        private Border SectionHead(Category c)
        {
            string title = c == Category.App ? "Apps" : c == Category.Background ? "Background" : "Windows";
            string about = c == Category.App ? "Apps with windows" : c == Category.Background ? "No windows, still running" : "Part of Windows, or run by someone else. Shown only";
            bool open = !folded.Contains(c);
            var h = new ListHead { Sum = UI.Text("", 11, Look.Quiet) };
            h.All = UI.Id(UI.Check(false, "Select all in " + title, on =>
            {
                foreach (AppItem i in engine.Items.Where(i => i.Category == c && engine.CanTouch(i) && i.Name.IndexOf(search, StringComparison.CurrentCultureIgnoreCase) >= 0)) if (on) engine.Selected.Add(i.Id); else engine.Selected.Remove(i.Id);
                update();
            }), "all|" + c);
            if (c == Category.System) h.All.Visibility = Visibility.Hidden;
            heads[c] = h;
            Mark arrow = UI.Icon(open ? Sign.Open : Sign.Next, 8, Look.Quiet, 2.6);
            StackPanel words = UI.Stack(0, UI.Text(title, 13, null, true), UI.Text(about, 11, Look.Quiet));
            words.Margin = new Thickness(12, 0, 0, 0);
            Key fold = UI.Press(UI.Columns(new double[] { 18, 18, -1 }, UI.At(arrow, HorizontalAlignment.Left), UI.Icon(c == Category.App ? Sign.Window : c == Category.Background ? Sign.Tray : Sign.Settings, 12.5, Look.Quiet), words), (open ? "Fold " : "Unfold ") + title, () => { if (!folded.Remove(c)) folded.Add(c); ordered = null; held = null; update(); FocusOn("fold|" + c, 0); }, 8);
            UI.Id(fold, "fold|" + c);
            fold.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            fold.Padding = new Thickness(6, 4, 6, 5);
            Grid g = UI.Columns(new double[] { 32, -1, 0 }, h.All, fold, h.Sum);
            h.Sum.Margin = new Thickness(8, 0, 0, 0);
            return new Border { Child = g, Height = 47, Padding = new Thickness(10, 0, 18, 0), BorderBrush = Look.Line, BorderThickness = new Thickness(0, 1, 0, 0) };
        }

        private RunningRow MakeRow(AppItem i)
        {
            string id = i.Id;
            Func<AppItem> now = () => engine.Items.FirstOrDefault(x => x.Id == id);
            var r = new RunningRow { Detail = UI.Text("", 11, Look.Quiet), Cpu = UI.At(UI.Text("", 11, Look.Quiet), HorizontalAlignment.Right), Size = UI.At(UI.Medium(UI.Text("", 13)), HorizontalAlignment.Right), Bar = new Meterbar(Look.NamedFill(Look.Accent, 1)) { Margin = new Thickness(11, 0, 4, 0) }, Tags = new StackPanel { Orientation = Orientation.Horizontal } };
            r.Check = UI.Id(UI.Check(false, i.Name, on => { if (on) engine.Selected.Add(id); else engine.Selected.Remove(id); update(); }), "tick|" + id);
            bool kept = engine.IsKept(i), system = i.Category == Category.System;
            Func<string, string, string, Action<AppItem>, Key> small = (sign, word, key, act) => { Key b = UI.Dot(sign, word, () => { AppItem a = now(); if (a != null) act(a); }, 26, 11); b.Height = 22; b.Radius = 6; return UI.Id(b, key + "|" + id); };
            r.Pause = small(Sign.Pause, "Pause " + i.Name, "pause", a => { if (engine.IsPaused(a)) engine.Resume(new[] { a }); else engine.Pause(new[] { a }); });
            r.Close = small(Sign.Close, "Close " + i.Name, "close", a => ConfirmClose(new List<AppItem> { a }, false));
            r.Pin = small(kept ? Sign.Pinned : Sign.Pin, kept ? "Stop keeping " + i.Name : "Never close or pause " + i.Name, "pin", a => engine.ToggleKeep(a));
            StackPanel buttons = UI.Row(2, r.Pause, r.Close, r.Pin);
            buttons.Margin = new Thickness(8, 0, 0, 0);
            if (system) { r.Check.Visibility = Visibility.Hidden; buttons.Visibility = Visibility.Collapsed; }
            TextBlock name = UI.Medium(UI.Text(i.Name, 13));
            StackPanel words = UI.Stack(0, UI.Columns(new double[] { 0, 0 }, name, r.Tags), Look.Simple ? null : r.Detail);
            Grid g = UI.Columns(new double[] { 32, 40, -1, 0, 78, Look.Simple ? 0 : 111, 80 }, r.Check, UI.At(AppImage(i, 28), HorizontalAlignment.Left), words, buttons, r.Cpu, Look.Simple ? null : r.Bar, r.Size);
            g.Background = Brushes.Transparent;
            var glow = new Border { Child = g, Padding = new Thickness(6, 0, 12, 0), CornerRadius = new CornerRadius(Look.Small) };
            r.Root = new Border { Child = glow, Height = 47, Padding = new Thickness(4, 1, 6, 1), BorderBrush = Look.Line, BorderThickness = new Thickness(0, 1, 0, 0) };
            // The buttons are there for the keyboard and a screen reader all the time. Out
            // of sight they cannot be hit, or a finger would close an app by surprise.
            Action light = () =>
            {
                bool on = r.Root.IsMouseOver || r.Root.IsKeyboardFocusWithin;
                buttons.Opacity = on ? 1 : 0;
                buttons.IsHitTestVisible = on;
                glow.Background = r.Root.IsMouseOver && Look.Contrast() == null ? Look.Tint(0.06) : null;
            };
            r.Root.MouseEnter += (s, e) => light();
            r.Root.MouseLeave += (s, e) => light();
            r.Root.IsKeyboardFocusWithinChanged += (s, e) => light();
            light();
            UI.OnMenu(r.Root, () => { AppItem a = now(); return a == null ? null : RowActions(a); });
            return r;
        }
        internal List<UI.Item> RowActions(AppItem i)
        {
            bool can = engine.CanTouch(i), paused = engine.IsPaused(i), kept = engine.IsKept(i);
            var all = new List<UI.Item>();
            if (i.Category != Category.System)
            {
                all.Add(new UI.Item(kept ? "Stop keeping this" : "Never close or pause this", () => engine.ToggleKeep(i), kept ? Sign.Pinned : Sign.Pin));
                all.Add(new UI.Item(paused ? "Resume" : "Pause", can || paused ? () => { if (paused) engine.Resume(new[] { i }); else engine.Pause(new[] { i }); } : (Action)null, paused ? Sign.Play : Sign.Pause));
                all.Add(new UI.Item("Close", can ? () => ConfirmClose(new List<AppItem> { i }, false) : (Action)null, Sign.Close));
                all.Add(null);
            }
            all.Add(new UI.Item("Show in Explorer", System.IO.Path.IsPathRooted(i.Path) ? () => Reveal(i.Path) : (Action)null, Sign.Folder));
            return all;
        }
        /// <summary>Opens the folder with the file marked in it. Nothing is run.</summary>
        internal static void Reveal(string path)
        {
            try { using (System.Diagnostics.Process.Start("explorer.exe", "/select,\"" + path + "\"")) { } }
            catch (System.ComponentModel.Win32Exception) { }
        }

        /// <summary>For the panel by the clock. Only the window has room for a question.</summary>
        internal void AskToClose(AppItem app) { if (app.Windows.Count == 0) Open("memory"); ConfirmClose(new List<AppItem> { app }, false); }

        private void ConfirmClose(List<AppItem> apps, bool force)
        {
            if (apps.Count == 0) return;
            List<AppItem> silent = force ? apps : apps.Where(i => i.Windows.Count == 0).ToList();
            // Apps with a window ask about unsaved work themselves.
            if (silent.Count == 0) { engine.Close(apps, false); return; }
            string names = string.Join(", ", silent.Take(5).Select(i => i.Name)) + (silent.Count > 5 ? " and " + (silent.Count - 5) + " more" : "");
            Ask(force ? "Force quit " + Format.Count(apps.Count, "app", "apps") + "?" : "Close " + Format.Count(apps.Count, "app", "apps") + "?",
                names + (silent.Count == 1 ? " ends" : " end") + " at once, without a chance to save. " + (force ? "Unsaved work is lost." : "Without a window there is no way to ask first."),
                force ? "Force Quit" : "Close", () =>
                {
                    // Looked up again: while the question was open an app may have been
                    // started anew, or closed the window that would have asked.
                    List<AppItem> now = engine.Items.Where(i => engine.CanTouch(i) && apps.Any(a => a.Id == i.Id)).ToList();
                    if (now.Count == 0) engine.Say("Nothing was closed: " + (silent.Count == 1 ? "it had" : "they had") + " already ended.");
                    else if (!force && now.Any(i => i.Windows.Count == 0 && silent.All(s => s.Id != i.Id))) ConfirmClose(now, false);
                    else engine.Close(now, force);
                });
        }
    }
}
