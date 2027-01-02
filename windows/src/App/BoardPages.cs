using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using Forms = System.Windows.Forms;

namespace Boost
{
    /// <summary>One thing on a map. Chosen, it takes its full colour and a tick.</summary>
    public sealed class MapTile : Key
    {
        private readonly TextBlock name, size;
        private readonly Mark sign;
        private readonly RowTick tick;
        private readonly string color;
        private readonly double part;
        private bool chosen, lit;
        public Action<bool> Pointed;

        public MapTile(string title, ulong bytes, string glyph, ImageSource picture, string color, double part, double w, double h, Action click)
        {
            this.color = color;
            this.part = part;
            Width = w; Height = h;
            Radius = Look.Matte ? 5 : 9;
            HorizontalContentAlignment = HorizontalAlignment.Stretch;
            VerticalContentAlignment = VerticalAlignment.Stretch;
            var all = new Grid { ClipToBounds = true };
            bool big = w > 150 && h > 90, words = w > 74 && h > 34;
            if (words)
            {
                name = UI.Text(title, big ? 14 : 11.5, null, true);
                if (h >= 70) { name.TextWrapping = TextWrapping.Wrap; name.MaxHeight = big ? 40 : 32; }
                size = UI.Text(Format.Bytes(bytes), big ? 12 : 10.5);
                StackPanel both = UI.Stack(1, name, h >= 48 ? size : null);
                both.Margin = new Thickness(10, 7, 26, 4);
                both.VerticalAlignment = VerticalAlignment.Top;
                all.Children.Add(both);
            }
            bool corner = w > 110 && h > 92;
            double edge = corner ? Math.Min(44, h * 0.28) : 18;
            if (corner || (!words && w > 24 && h > 24))
            {
                FrameworkElement what = picture != null ? new Image { Source = picture, Width = edge, Height = edge } : (FrameworkElement)(sign = new Mark(glyph, edge / 1.22, Look.Ink, corner ? 1.5 : 1.9));
                what.HorizontalAlignment = corner ? HorizontalAlignment.Right : HorizontalAlignment.Center;
                what.VerticalAlignment = corner ? VerticalAlignment.Bottom : VerticalAlignment.Center;
                what.Margin = corner ? new Thickness(0, 0, 10, 9) : new Thickness();
                all.Children.Add(what);
            }
            if (w > 40 && h > 30) { tick = new RowTick(false) { Width = 14, Height = 14, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 7, 7, 0), Visibility = Visibility.Hidden }; all.Children.Add(tick); }
            Content = all;
            AutomationProperties.SetName(this, title + ", " + Format.Bytes(bytes));
            ToolTip = title + ", " + Format.Bytes(bytes);
            if (click != null) Click += (s, e) => click(); else { IsHitTestVisible = false; Focusable = false; }
            MouseEnter += (s, e) => { if (Pointed != null) Pointed(true); };
            MouseLeave += (s, e) => { if (Pointed != null) Pointed(false); };
            Dress();
        }
        public bool Chosen { set { if (chosen == value) return; chosen = value; Dress(); InvalidateVisual(); } }
        public bool Lit { set { if (lit == value) return; lit = value; InvalidateVisual(); } }
        private void Dress()
        {
            bool forced = Look.Contrast() != null;
            Brush ink = !chosen ? Look.Ink : forced ? Look.Paper : Brushes.Black;
            // So that a high contrast theme, and whoever checks one, sees what the words lie on.
            Background = !forced ? Brushes.Transparent : chosen ? Look.Ink : Look.Card;
            if (name != null) name.Foreground = ink;
            if (size != null) size.Foreground = forced || chosen ? ink : Look.Quiet;
            if (sign != null) { sign.Foreground = chosen || forced || color == null ? ink : Look.Named(color); sign.Opacity = chosen ? 0.7 : 0.9; }
            if (tick != null) { tick.On = chosen; tick.Visibility = chosen ? Visibility.Visible : Visibility.Hidden; }
        }
        protected override void Paint(DrawingContext dc, Rect box, double r, double heat)
        {
            if (Look.Contrast() != null) { dc.DrawRoundedRectangle(Background, new Pen(Look.Ink, heat > 0.5 || lit ? 2.5 : 1), box, r, r); return; }
            if (chosen) dc.DrawRoundedRectangle(Look.NamedFill(color, 1), null, box, r, r);
            else
            {
                dc.DrawRoundedRectangle(Look.PaperTint(Look.Matte ? 0.15 : 0.55), null, box, r, r);
                dc.DrawRoundedRectangle(color == null ? Look.Tint(0.06) : Look.NamedFill(color, 0.20 + 0.36 * part), null, box, r, r);
            }
            double line = Math.Max(lit ? 1 : 0, Math.Min(1, heat));
            if (line > 0) dc.DrawRoundedRectangle(null, new Pen(Look.Tint(0.55 * line), 1.5), new Rect(0.75, 0.75, Math.Max(0, box.Width - 1.5), Math.Max(0, box.Height - 1.5)), r, r);
        }
    }

    /// <summary>One kind of thing on the disk, with what it is made of inside. All of it opens its screen.</summary>
    public sealed class GroupTile : Key
    {
        private readonly string color;
        public GroupTile(string color, UIElement inside, string name, Action click)
        {
            this.color = color;
            Radius = Look.Medium;
            Content = inside;
            HorizontalContentAlignment = HorizontalAlignment.Left;
            VerticalContentAlignment = VerticalAlignment.Top;
            AutomationProperties.SetName(this, name);
            Click += (s, e) => click();
        }
        protected override void Paint(DrawingContext dc, Rect box, double r, double heat)
        {
            if (Look.Contrast() != null) { dc.DrawRoundedRectangle(Look.Card, new Pen(Look.Ink, heat > 0.5 ? 2.5 : 1), box, r, r); return; }
            double hot = Math.Min(1, heat);
            dc.DrawRoundedRectangle(Look.Matte ? Look.Card : Look.PaperTint(0.6), null, box, r, r);
            dc.DrawRoundedRectangle(Look.NamedFill(color, 0.10 + 0.10 * hot), new Pen(Look.NamedFill(color, 0.28 + 0.42 * hot), 1), new Rect(0.5, 0.5, Math.Max(0, box.Width - 1), Math.Max(0, box.Height - 1)), r, r);
        }
    }

    /// <summary>What was left running, the disk, and the screens that belong to Boost Pro.</summary>
    public sealed partial class MainWindow
    {
        // The board: a map of sizes over a list of the same things.

        private sealed class BoardItem
        {
            public string Id, Name, Detail, Caution, Note, Path, Help, Sign;
            public ImageSource Picture;
            public ulong Bytes;
            /// <summary>In use, so it is shown and cannot be chosen.</summary>
            public bool Fixed;
        }

        /// <summary>Lays out the tiles again whenever the room for them changes. Sizes under a seventieth of all are drawn a little larger, or nobody could hit them.</summary>
        private static Canvas Tiles<T>(List<T> items, Func<T, ulong> bytes, double height, double gap, Func<T, int, double, double, FrameworkElement> make, double least = 1.0 / 70)
        {
            var canvas = new Canvas { Height = height, ClipToBounds = true };
            double sum = items.Sum(i => (double)bytes(i));
            canvas.SizeChanged += (s, e) =>
            {
                if (!e.WidthChanged) return;
                canvas.Children.Clear();
                Treemap.Tile[] at = Treemap.Layout(items.Select(i => Math.Max(sum * least, bytes(i))).OrderByDescending(v => v).ToList(), e.NewSize.Width + gap, height + gap);
                for (int i = 0; i < items.Count; i++)
                {
                    double w = Math.Floor(at[i].W - gap), h = Math.Floor(at[i].H - gap);
                    if (w < 4 || h < 4) continue;
                    FrameworkElement tile = make(items[i], i, w, h);
                    tile.Width = w; tile.Height = h;
                    Canvas.SetLeft(tile, Math.Round(at[i].X));
                    Canvas.SetTop(tile, Math.Round(at[i].Y));
                    canvas.Children.Add(tile);
                }
            };
            return canvas;
        }

        /// <summary>Adds map and list, and returns what brings both up to date after a choice.</summary>
        private Action Board(StackPanel content, List<BoardItem> items, string color, Func<BoardItem, bool> has, Action<BoardItem, bool> choose, Action<BoardItem> open)
        {
            items = items.OrderByDescending(i => i.Bytes).ToList();
            var tiles = new Dictionary<string, MapTile>();
            var ticks = new Dictionary<string, KeyValuePair<Tick, RowTick>>();
            Action refresh = () =>
            {
                foreach (BoardItem i in items)
                {
                    bool on = has != null && has(i);
                    MapTile t;
                    if (tiles.TryGetValue(i.Id, out t)) t.Chosen = on;
                    KeyValuePair<Tick, RowTick> r;
                    if (ticks.TryGetValue(i.Id, out r)) { r.Key.IsChecked = on; if (r.Value != null) r.Value.On = on; }
                }
            };
            List<BoardItem> sized = items.Where(i => i.Bytes > 0).ToList();
            if (!Look.Simple && sized.Count > 0)
            {
                List<BoardItem> top = sized.Take(24).ToList();
                if (sized.Count > 24) top.Add(new BoardItem { Id = null, Name = sized.Count - 24 + " more", Bytes = DiskState.Sum(sized.Skip(24).Select(i => i.Bytes)), Sign = Sign.More });
                content.Children.Add(Tiles(top, i => i.Bytes, sized.Count < 5 ? 180 : 270, 4, (i, n, w, h) =>
                {
                    Action press = i.Id == null || i.Fixed ? null : open != null ? () => open(i) : (Action)(() => { choose(i, !has(i)); update(); });
                    var t = new MapTile(i.Name, i.Bytes, i.Sign, i.Picture, i.Id == null ? null : color, 1 - n / (double)(top.Count + 2), w, h, press);
                    if (i.Id == null) return t;
                    UI.Id(t, "map|" + i.Id);
                    tiles[i.Id] = t;
                    t.Chosen = has != null && has(i);
                    t.Pointed = over => { KeyValuePair<Tick, RowTick> r; if (ticks.TryGetValue(i.Id, out r)) r.Key.Lit = over; };
                    return t;
                }));
            }
            var list = new StackPanel();
            foreach (BoardItem each in items)
            {
                BoardItem i = each;
                FrameworkElement what = i.Picture != null ? AppImage(i.Picture, i.Name, 26) : UI.Tile(i.Sign, 15, Look.Named(color), null, 26, 0);
                StackPanel words = UI.Stack(1, UI.Medium(UI.Text(i.Name, 13)), string.IsNullOrEmpty(i.Detail) ? null : UI.Wrapped(i.Detail, 11.5, Look.Quiet), i.Caution == null ? null : UI.Wrapped(i.Caution, 11.5, Look.Caution), i.Note == null ? null : UI.Text(i.Note, 11.5, Look.Quiet));
                words.Margin = new Thickness(12, 0, 12, 0);
                TextBlock size = UI.At(UI.Text(i.Bytes == 0 ? "–" : Format.Bytes(i.Bytes), 13, null, true), HorizontalAlignment.Right);
                var tick = new RowTick(false);
                UIElement lead = open != null ? null : i.Fixed ? UI.Icon(Sign.Lock, 11, Look.Quiet) : (UIElement)tick;
                Grid g = UI.Columns(new double[] { open != null ? 0 : 28, 26, -1, 0, open != null ? 20 : 0 }, lead, what, words, size, open == null ? null : UI.At(UI.Icon(Sign.Next, 9, Look.Quiet, 2.4), HorizontalAlignment.Right));
                g.Margin = new Thickness(14, 8, 16, 8);
                Control row;
                if (open != null)
                {
                    Key b = UI.Press(g, i.Name, () => open(i), 0);
                    b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                    row = b;
                }
                else
                {
                    Tick t = UI.Check(false, i.Name, on => { choose(i, on); update(); }, TickKind.Row);
                    t.Content = g;
                    t.Color = color;
                    t.IsEnabled = !i.Fixed;
                    t.MouseEnter += (s, e) => { MapTile m; if (tiles.TryGetValue(i.Id, out m)) m.Lit = true; };
                    t.MouseLeave += (s, e) => { MapTile m; if (tiles.TryGetValue(i.Id, out m)) m.Lit = false; };
                    ticks[i.Id] = new KeyValuePair<Tick, RowTick>(t, i.Fixed ? null : tick);
                    row = t;
                }
                UI.Id(row, "tick|" + i.Id);
                row.MinHeight = 52;
                if (i.Help != null) row.ToolTip = i.Help;
                if (i.Path != null)
                {
                    UI.OnMenu(row, () => PathActions(i.Path));
                }
                if (list.Children.Count > 0) list.Children.Add(new Border { Height = 1, Background = Look.Line, Margin = new Thickness(open != null ? 52 : 82, 0, 0, 0) });
                list.Children.Add(row);
            }
            var inside = new Border { Child = list };
            // Cut to the shape of the card, or the colour of a chosen row would stick out at its corners.
            inside.SizeChanged += (s, e) => inside.Clip = new RectangleGeometry(new Rect(e.NewSize), Look.Large - 1, Look.Large - 1);
            content.Children.Add(new Glass { Child = inside, Radius = Look.Large, Cover = 0.55, Padding = new Thickness(1) });
            return refresh;
        }
        internal static List<UI.Item> PathActions(string path)
        {
            return new List<UI.Item> { new UI.Item("Show in Explorer", () => Reveal(path), Sign.Folder), new UI.Item("Copy Path", () => { try { Clipboard.SetText(path); } catch (System.Runtime.InteropServices.COMException) { } }, Sign.Copy) };
        }

        /// <summary>What is chosen, and the one button that acts on it.</summary>
        private Grid BoardBar(UIElement left, string hint, string verb, string sign, Action act, Func<KeyValuePair<int, ulong>> chosen, out Action refresh)
        {
            TextBlock words = UI.At(UI.Text("", 12, Look.Quiet), HorizontalAlignment.Right);
            words.Margin = new Thickness(8, 0, 14, 0);
            Key b = UI.Pill(sign, engine.Busy == null ? verb : engine.Busy + "…", act, true, 36);
            b.MinWidth = 118;
            UI.Id(b, "act");
            refresh = () =>
            {
                KeyValuePair<int, ulong> c = chosen();
                words.Text = c.Key == 0 ? hint : c.Key + " chosen, " + Format.Bytes(c.Value);
                b.IsEnabled = c.Key > 0 && engine.Busy == null && !engine.Disk.Scanning;
            };
            return UI.Columns(new double[] { 0, -1, 0 }, left, words, b);
        }
        /// <summary>Chooses all of them, or none once all are.</summary>
        private Key AllOrNone(Func<bool> all, Action<bool> set, out Action refresh)
        {
            Key b = null;
            b = UI.Pill(null, "Choose All", () => { set(!all()); update(); }, false, 28);
            refresh = () => UI.Say(b, all() ? "Choose None" : "Choose All");
            return b;
        }
        private static KeyValuePair<int, ulong> Total(IEnumerable<ulong> sizes) { List<ulong> all = sizes.ToList(); return new KeyValuePair<int, ulong>(all.Count, DiskState.Sum(all)); }

        /// <summary>A screen with nothing on it says why, and what would bring something.</summary>
        private static Glass Nothing(string sign, string title, string detail, params UIElement[] controls)
        {
            var art = new Grid { Width = 116, Height = 116, HorizontalAlignment = HorizontalAlignment.Center };
            art.Children.Add(new Ellipse { Width = 112, Height = 112, Fill = Look.NamedFill(Look.Accent, 0.05) });
            art.Children.Add(new Ellipse { Width = 92, Height = 92, Stroke = Look.NamedFill(Look.Accent, 0.14), StrokeThickness = 1 });
            art.Children.Add(new Ellipse { Width = 72, Height = 72, Fill = Look.NamedFill(Look.Accent, 0.13) });
            art.Children.Add(UI.At(UI.Icon(sign, 26, Look.Brand, 1.6), HorizontalAlignment.Center));
            Mark shine = UI.At(UI.Icon(Sign.Sparkles, 11, Look.Brand), HorizontalAlignment.Center);
            shine.RenderTransform = new TranslateTransform(38, -36);
            art.Children.Add(shine);
            TextBlock words = UI.Wrapped(detail, 12, Look.Quiet);
            words.MaxWidth = 360;
            words.TextAlignment = TextAlignment.Center;
            words.HorizontalAlignment = HorizontalAlignment.Center;
            StackPanel all = UI.Stack(6, art, UI.At(UI.Text(title, 17, null, true), HorizontalAlignment.Center), words);
            if (controls.Length > 0) { StackPanel row = UI.At(UI.Row(8, controls), HorizontalAlignment.Center); row.Margin = new Thickness(0, 14, 0, 0); all.Children.Add(row); }
            Glass g = UI.Card(all, 0);
            g.Padding = new Thickness(44, 34, 44, 34);
            return g;
        }

        // Left running

        private void StrayPage()
        {
            List<Stray> all = engine.StrayList;
            TextBlock sub;
            var content = new StackPanel();
            Key again = UI.Dot(Sign.Refresh, "Check Again", engine.CheckStrays, 30, 13);
            if (engine.StrayCheckFailed || !engine.StraysChecked || all.Count == 0)
            {
                content.Children.Add(Header("Left Running", "Programs that kept going after you closed what started them.", again, out sub));
                Glass none = engine.StrayCheckFailed ? Nothing(Sign.Warning, "Couldn't check", "Windows did not say which programs are in use, so nothing is listed as left running.", UI.Pill(Sign.Refresh, "Try Again", engine.CheckStrays))
                    : !engine.StraysChecked ? Nothing(Sign.Moon, "Looking…", "This takes a moment.")
                    : Nothing(Sign.Seal, "Nothing left running", "When you close a terminal or an app and something it started keeps going, it shows up here with the memory it still holds.");
                none.Margin = new Thickness(0, 14, 0, 0);
                content.Children.Add(none);
                SetPage(content, null);
                return;
            }
            content.Children.Add(Header(Format.Bytes(DiskState.Sum(all.Select(s => s.Bytes))) + " still held", "What started these is closed, but they kept running. Quit the ones you do not need.", again, out sub));
            var items = all.Select(s => new BoardItem
            {
                Id = s.Id.Pid + ":" + s.Id.Start, Name = s.Title, Bytes = s.Bytes, Help = s.Command + (s.Folder == null ? "" : "\n" + s.Folder), Path = s.Folder,
                Sign = s.Kind == StrayKind.DevServer ? Sign.Globe : s.Kind == StrayKind.McpServer ? Sign.Nodes : s.Kind == StrayKind.Agent ? Sign.Agent : Sign.Shell,
                Detail = s.Name + ", running for " + Format.Ago(DateTime.UtcNow - DateTime.FromFileTimeUtc(s.Id.Start)) + (s.Members.Count > 1 ? ", " + s.Members.Count + " processes" : ""),
            }).ToList();
            Func<string, ProcessKey> key = id => all.First(s => s.Id.Pid + ":" + s.Id.Start == id).Id;
            Func<List<Stray>> chosen = () => all.Where(s => engine.SelectedStrays.Contains(s.Id)).ToList();
            Action board = Board(content, items, "Violet", i => engine.SelectedStrays.Contains(key(i.Id)), (i, on) => { if (on) engine.SelectedStrays.Add(key(i.Id)); else engine.SelectedStrays.Remove(key(i.Id)); }, null);
            Action bar, every;
            Key both = AllOrNone(() => chosen().Count == all.Count, on => { if (on) engine.SelectedStrays.UnionWith(all.Select(s => s.Id)); else engine.SelectedStrays.Clear(); }, out every);
            Grid actions = BoardBar(both, "Click what you want to quit", "Quit", Sign.CloseRound, () => Ask("Quit " + Format.Count(chosen().Count, "leftover", "leftovers") + "?",
                "They end at once, with everything they started. Windows has no gentler way to ask a program without a window, so anything they had not saved is lost.", "Quit", engine.QuitStrays), () => Total(chosen().Select(s => s.Bytes)), out bar);
            Gap(content, 14);
            SetPage(content, actions);
            update = board + bar + every;
        }
        private static void Gap(StackPanel content, double gap) { for (int i = 1; i < content.Children.Count; i++) { var f = (FrameworkElement)content.Children[i]; f.Margin = new Thickness(f.Margin.Left, gap, f.Margin.Right, f.Margin.Bottom); } }

        // Disk space

        private static readonly string[][] Sections = {
            new[] { "overview", Sign.Grid, "Overview", "Mint", "" }, new[] { "caches", Sign.Box, "Caches", "Mint", "Kept by apps and tools to save time" }, new[] { "projects", Sign.Hammer, "Projects", "Violet", "Build folders in projects you have left alone" },
            new[] { "large", Sign.File, "Large Files", "Coral", "The biggest files in your own folders" }, new[] { "models", Sign.Chip, "AI Models", "Amber", "Downloaded by Ollama, Hugging Face and LM Studio" }, new[] { "apps", Sign.Apps, "Apps", "Sky", "Installed apps, to uninstall the ones you do not use" },
        };

        private FrameworkElement DiskTabs()
        {
            var tabs = new StackPanel { Orientation = Orientation.Horizontal };
            Action<string, string, string, Brush, bool> add = (id, sign, name, color, locked) =>
            {
                bool on = section == id;
                Mark mark = Look.Simple ? null : UI.Icon(sign, locked ? 9.5 : 11.5, on ? Look.Paper : color);
                Key b = UI.Press(UI.Row(6, mark, UI.Text(name, 12.5, on ? Look.Paper : Look.Quiet, true)), name, () => { section = id; engine.Disk.Ticked.Clear(); Show("disk"); }, Look.Matte ? 6 : 13, on ? Face.Ink : Face.Ghost);
                b.Height = 27;
                b.Padding = new Thickness(9, 0, 10, 1);
                if (tabs.Children.Count > 0) b.Margin = new Thickness(2, 0, 0, 0);
                AutomationProperties.SetItemStatus(b, on ? "Open" : "");
                if (locked) b.ToolTip = name + ", in Boost Pro";
                tabs.Children.Add(UI.Id(b, "tab|" + id));
            };
            foreach (string[] s in Sections) add(s[0], s[1], s[2], Look.Named(s[3]), false);
            if (ShowsPro) foreach (LockedScreen l in Locked.Where(l => !l.InSide)) add("pro|" + l.Id, Sign.Lock, l.Title, Look.Quiet, true);
            // Nine of them are wider than the smallest window, and get a little smaller there.
            return new Viewbox { Child = UI.Capsule(tabs, 35, new Thickness(4, 0, 4, 0)), StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Center };
        }

        private void DiskPage()
        {
            if (section.StartsWith("pro|", StringComparison.Ordinal)) { if (ShowsPro) { LockedPage(section.Substring(4), DiskTabs()); return; } section = "overview"; }
            FrameworkElement tabs = DiskTabs();
            var content = new StackPanel();
            if (section == "overview") { Action all = Overview(content); Gap(content, 12); SetPage(content, null, tabs); update = all; return; }

            DiskState d = engine.Disk;
            string[] here = Sections.First(s => s[0] == section);
            // The apps have a search beside it, and no room for its words.
            Key scan = d.Scanned && section != "apps" ? UI.Pill(d.Scanning ? Sign.Close : Sign.Refresh, d.Scanning ? "Stop Scanning" : "Scan Again", d.Scanning ? (Action)d.Stop : d.Scan, false, 30)
                : UI.Dot(d.Scanning ? Sign.Close : Sign.Refresh, d.Scanning ? "Stop Scanning" : "Scan Again", d.Scanning ? (Action)d.Stop : d.Scan, 30, 13);
            UI.Id(scan, "scan again");
            scan.IsEnabled = engine.Busy == null;
            TextBlock sub;
            UIElement bar = null;
            Action refresh = delegate { };
            if (!d.Scanned)
            {
                content.Children.Add(Header(here[2], here[4] + ".", scan, out sub));
                content.Children.Add(d.Scanning ? Nothing(here[1], section == "caches" ? "Measuring caches…" : "Looking…", "This can take a minute. Boost only reads, it changes nothing.", UI.Pill(Sign.Close, "Stop Scanning", d.Stop))
                    : Nothing(here[1], "Not measured yet", "A scan only reads, it changes nothing.", UI.Id(UI.Pill(Sign.Refresh, "Scan Everything", d.Scan, true), "scan")));
            }
            else if (section == "caches") bar = Caches(content, d, scan, out refresh);
            else if (section == "apps") AppsBoard(content, d, scan);
            else bar = Items(content, d, scan, section == "projects" ? d.Projects : section == "large" ? d.Large : d.Models, out refresh);
            Gap(content, 14);
            SetPage(content, bar, tabs);
            update = refresh;
        }

        /// <summary>A pill that shows one value and offers the others.</summary>
        private Key Choice(string about, int[] values, Func<int, string> name, int current, Action<int> pick)
        {
            Key b = null;
            b = UI.Press(UI.Row(5, UI.Text(about, 12, Look.Quiet), UI.Medium(UI.Text(name(current), 12)), UI.Icon(Sign.Open, 8, Look.Quiet, 2.8)), about, () => UI.Drop(b, values.Select(v => new UI.Item(name(v), () => pick(v), null, v == current))), Look.Round(28), Face.Frost);
            b.Height = 28;
            b.Padding = new Thickness(12, 0, 10, 1);
            AutomationProperties.SetHelpText(b, name(current));
            return b;
        }
        private Key Rule(string about, int[] values, Func<int, string> name, int current, string key)
        {
            return Choice(about, values, name, current, v => { engine.Settings.Set(key, v.ToString()); if (engine.Disk.Scanned) engine.Disk.Scan(); Show(tab); });
        }

        private void AddFolder()
        {
            if (engine.Sample) return;
            using (var pick = new Forms.FolderBrowserDialog { Description = "A folder that holds your projects" })
            {
                if (pick.ShowDialog() != Forms.DialogResult.OK) return;
                if (engine.Disk.AddRoot(pick.SelectedPath)) engine.Disk.Scan();
                else engine.Say("That folder holds more than projects. Pick one inside it.");
            }
        }

        private sealed class Group { public string[] Section; public ulong Bytes; public List<BoardItem> Items; }
        private List<Group> Groups()
        {
            DiskState d = engine.Disk;
            Func<int, IEnumerable<BoardItem>, Group> group = (n, items) => { List<BoardItem> all = items.Where(i => i.Bytes > 0).OrderByDescending(i => i.Bytes).ToList(); return new Group { Section = Sections[n], Items = all, Bytes = DiskState.Sum(all.Select(i => i.Bytes)) }; };
            Func<DiskItem, BoardItem> file = i => new BoardItem { Name = i.Name, Bytes = i.Bytes };
            return new List<Group> { group(1, d.Caches.Select(c => new BoardItem { Name = c.Name, Bytes = c.Bytes })), group(2, d.Projects.Select(file)), group(3, d.Large.Select(file)), group(4, d.Models.Select(file)), group(5, d.Apps.Select(a => new BoardItem { Name = a.Name, Bytes = a.Bytes, Picture = AppIcons.For(a.Icon) })) };
        }

        private Action Overview(StackPanel content)
        {
            DiskState d = engine.Disk;
            Key scan = UI.Id(d.Scanning ? UI.Pill(Sign.Close, "Stop Scanning", d.Stop, false, 36) : UI.Pill(Sign.Refresh, d.Scanned ? "Scan Again" : "Scan Everything", d.Scan, !d.Scanned, 36), "scan");
            scan.IsEnabled = engine.Busy == null;
            Key clean = UI.Id(UI.Pill(Sign.Sparkles, engine.Busy == null ? "Clean Safe Items" : engine.Busy + "…", () => ConfirmClean(d.Caches.Where(c => c.Caution == null && c.Bytes > 0).ToList()), true, 36), "clean");
            clean.IsEnabled = d.SafeBytes > 0 && engine.Busy == null && !d.Scanning;
            TextBlock sub;
            content.Children.Add(Header("Disk Space", d.Scanning ? "Measuring what fills it…" : Look.Simple && d.Scanned ? Format.Bytes(d.SafeBytes) + " is safe to clean." : "What fills your disk, and what can go.", UI.Row(10, scan, d.Scanned ? clean : null), out sub));
            List<Group> groups = Groups(), found = groups.Where(g => g.Bytes > 0).OrderByDescending(g => g.Bytes).ToList();
            Func<ulong> usedNow = () => d.Total - d.Free;
            d.ReadDrives();
            string about0 = sub.Text;
            Action progress = () => { d.ReadDrives(); sub.Text = d.Progress ?? about0; };

            if (Look.Simple)
            {
                TextBlock value, about;
                Meterbar bar;
                content.Children.Add(SimpleFigure(out value, out about, out bar));
                if (d.Drives.Count > 1) content.Children.Add(DrivesCard());
                content.Children.Add(WhereToLook(groups));
                return () => { progress(); value.Text = Format.Whole(usedNow()) + " used"; about.Text = "of " + Format.Whole(d.Total) + ", " + Format.Whole(d.Free) + " free"; bar.Set(d.Total == 0 ? 0 : (double)usedNow() / d.Total); };
            }

            var grid = new DotGrid(Look.Paper);
            var used = new StatCard(Sign.Disk, "Used", grid, Face.Ink);
            var safe = new StatCard(Sign.Sparkles, "Safe to clean", null, Face.Accent);
            var largest = new StatCard(found.Count == 0 ? Sign.Layers : found[0].Section[1], "Largest");
            var removed = new StatCard(Sign.Bin, "Removed so far");
            content.Children.Add(Side(12, used, safe, largest, removed));

            var segments = new Segments(12);
            var legend = new WrapPanel();
            content.Children.Add(UI.Card(UI.Stack(12, segments, legend), 16));
            if (d.Drives.Count > 1) content.Children.Add(DrivesCard());
            if (found.Count > 0) content.Children.Add(Mosaic(found));
            else content.Children.Add(d.Scanning ? Nothing(Sign.Disk, "Measuring what fills it…", "Caches, old builds, large files, AI models and apps. Boost only reads, it changes nothing.")
                : d.Scanned ? Nothing(Sign.Seal, "Nothing worth cleaning", "No caches, old builds, large files or AI models were found.") : Nothing(Sign.Disk, "Not measured yet", "Scan to see what fills your disk. A scan only reads, it changes nothing."));
            Grid last = UI.Columns(new double[] { -1, -1 }, WhereToLook(groups), RemovedCard());
            ((FrameworkElement)last.Children[1]).Margin = new Thickness(12, 0, 0, 0);
            content.Children.Add(last);

            return () =>
            {
                progress();
                ulong total = d.Total, full = usedNow();
                used.Set(Format.Whole(full), "of " + Format.Whole(total), Format.Whole(d.Free) + " free");
                grid.Set(total == 0 ? 0 : (double)full / total);
                safe.Set(d.Scanned ? Format.Bytes(d.SafeBytes) : "–", "", d.Scanned ? "Comes back when needed" : "Not measured yet");
                largest.Set(found.Count == 0 ? "–" : Format.Whole(found[0].Bytes), "", found.Count > 0 ? found[0].Section[2] : d.Scanned ? "Nothing found" : "Not measured yet");
                removed.Set(d.Removed == 0 ? "None" : Format.Bytes(d.Removed), "", "With Boost");
                ulong known = DiskState.Sum(found.Select(g => g.Bytes)), other = full > known ? full - known : 0;
                var parts = found.Select(g => new { Name = g.Section[2], g.Bytes, Brush = Look.NamedFill(g.Section[3], 1) }).ToList();
                parts.Add(new { Name = "Windows and other", Bytes = other, Brush = Look.Tint(0.28) });
                parts.Add(new { Name = "Free", Bytes = d.Free, Brush = Look.Tint(Look.Dark ? 0.08 : 0.12) });
                segments.Set(parts.Select(p => new KeyValuePair<double, Brush>(p.Bytes, p.Brush)));
                legend.Children.Clear();
                foreach (var p in parts)
                {
                    StackPanel one = UI.Row(6, new Ellipse { Width = 7, Height = 7, Fill = p.Brush, VerticalAlignment = VerticalAlignment.Center }, UI.Text(p.Name, 11, Look.Quiet), UI.Text(Format.Whole(p.Bytes), 11, null, true));
                    one.Margin = new Thickness(0, 0, 16, 2);
                    legend.Children.Add(one);
                }
            };
        }

        /// <summary>One line for each drive. The main one is always part of it, the others when somebody says so.</summary>
        private Glass DrivesCard()
        {
            var rows = new List<UIElement> { UI.Heavy(UI.Text("Disks", 14)), UI.Wrapped("Boost looks for large files and old builds on the ones you switch on. Windows, programs and games there are left out.", 11, Look.Quiet) };
            rows.AddRange(DriveLines());
            return UI.Card(UI.Stack(8, rows.ToArray()), 14);
        }
        private IEnumerable<UIElement> DriveLines()
        {
            DiskState d = engine.Disk;
            foreach (Drive each in d.Drives)
            {
                Drive drive = each;
                string about = Format.Whole(drive.Total - drive.Free) + " used of " + Format.Whole(drive.Total) + ", " + Format.Whole(drive.Free) + " free" + (drive.NoBin ? ". It has no Recycle Bin, so Boost shows what is there and moves nothing" : "");
                if (drive.IsMain) { yield return Line(drive.Name, about, UI.Text("Always on", 11, Look.Quiet)); continue; }
                Grid line = Switch(drive.Name, about, d.LooksOn(drive), on => { if (engine.Busy == null) d.LookOn(drive, on); });
                line.IsEnabled = engine.Busy == null && !d.Scanning;
                yield return line;
            }
        }

        /// <summary>Everything found at once: a box for each kind, with its biggest things inside.</summary>
        private Canvas Mosaic(List<Group> groups)
        {
            bool forced = Look.Contrast() != null;
            return Tiles(groups, g => g.Bytes, 320, 8, (g, n, w, h) =>
            {
                string[] s = g.Section;
                var inside = new Canvas { Width = w, Height = h, ClipToBounds = true };
                Mark mark = UI.Icon(s[1], 11, Look.Named(s[3]));
                TextBlock title = UI.Text(s[2], 12, null, true), size = UI.Text(Format.Bytes(g.Bytes), 12, null, true);
                title.Margin = new Thickness(6, 0, 0, 0);
                Grid head = UI.Columns(new double[] { 0, -1, 0 }, mark, w > 92 ? title : null, w > 165 ? size : null);
                head.Width = Math.Max(0, w - 20);
                head.Height = 26;
                Canvas.SetLeft(head, 10);
                Canvas.SetTop(head, 1);
                inside.Children.Add(head);
                double iw = w - 12, ih = h - 26 - 6;
                int most = (int)Math.Max(1, Math.Min(9, iw * ih / 7000));
                List<BoardItem> top = g.Items.Take(most).ToList();
                if (g.Items.Count > most) top.Add(new BoardItem { Name = g.Items.Count - most + " more", Bytes = DiskState.Sum(g.Items.Skip(most).Select(i => i.Bytes)) });
                double sum = top.Sum(i => (double)i.Bytes);
                if (iw > 12 && ih > 12)
                {
                    // In the order of size, with the rest at the end, however large that is.
                    Treemap.Tile[] at = Treemap.Layout(top.Select(i => Math.Max(sum / 40, i.Bytes)).ToList(), iw + 3, ih + 3);
                    for (int i = 0; i < top.Count; i++)
                    {
                        double tw = at[i].W - 3, th = at[i].H - 3;
                        if (tw < 3 || th < 3) continue;
                        bool lead = i == 0;
                        Brush ink = !lead ? Look.Ink : forced ? Look.Paper : Brushes.Black;
                        FrameworkElement words = null;
                        if (tw > 62 && th > 26)
                        {
                            TextBlock name = UI.Text(top[i].Name, 11, ink, true);
                            if (th > 58) { name.TextWrapping = TextWrapping.Wrap; name.MaxHeight = 31; }
                            words = UI.Stack(0, name, th > 38 ? UI.Text(Format.Bytes(top[i].Bytes), 10.5, ink) : null);
                            words.Margin = new Thickness(8, 5, 5, 3);
                            words.VerticalAlignment = VerticalAlignment.Top;
                            if (((StackPanel)words).Children.Count > 1) ((StackPanel)words).Children[1].Opacity = forced ? 1 : 0.8;
                        }
                        else if (top[i].Picture != null && tw > 24 && th > 24) words = UI.At(AppImage(top[i].Picture, top[i].Name, 22), HorizontalAlignment.Center);
                        var tile = new Border { Width = tw, Height = th, CornerRadius = new CornerRadius(Math.Min(Look.Matte ? 4 : 7, Math.Min(tw, th) / 2)), Child = words, ClipToBounds = true };
                        tile.Background = forced ? (lead ? Look.Ink : Look.Card) : Look.NamedFill(s[3], lead ? 0.95 : 0.16 + 0.3 * (1 - i / (double)(top.Count + 3)));
                        if (forced) { tile.BorderBrush = Look.Ink; tile.BorderThickness = new Thickness(1); }
                        Canvas.SetLeft(tile, 6 + at[i].X);
                        Canvas.SetTop(tile, 26 + at[i].Y);
                        inside.Children.Add(tile);
                    }
                }
                return UI.Id(new GroupTile(s[3], inside, s[2] + ", " + Format.Bytes(g.Bytes), () => { section = s[0]; engine.Disk.Ticked.Clear(); Show("disk"); }), "group|" + s[0]);
            }, 1.0 / 12);
        }

        private Glass WhereToLook(List<Group> groups)
        {
            DiskState d = engine.Disk;
            var rows = new List<UIElement> { UI.Heavy(UI.Text(Look.Simple ? "" : "Where to look", 14)) };
            if (Look.Simple) rows.Clear();
            foreach (Group each in groups)
            {
                string[] s = each.Section;
                TextBlock size = UI.Text(d.Scanning ? "Measuring…" : !d.Scanned ? "Not measured" : each.Bytes == 0 ? "Nothing found" : Format.Bytes(each.Bytes), 12, d.Scanned && each.Bytes > 0 ? Look.Ink : Look.Quiet, d.Scanned && each.Bytes > 0);
                StackPanel words = UI.Stack(0, UI.Medium(UI.Text(s[2], 13)), UI.Text(s[4], 11, Look.Quiet));
                words.Margin = new Thickness(10, 0, 8, 0);
                Key row = UI.Press(UI.Columns(new double[] { 0, -1, 0, 20 }, UI.Tile(s[1], 12, Look.Named(s[3]), Look.Contrast() != null ? null : Look.NamedFill(s[3], 0.15), 28, Look.Matte ? 5 : 8), words, size, UI.At(UI.Icon(Sign.Next, 9, Look.Quiet, 2.4), HorizontalAlignment.Right)), s[2] + ", " + size.Text, () => { section = s[0]; engine.Disk.Ticked.Clear(); Show("disk"); }, Look.Small);
                row.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                row.Height = 42;
                row.Padding = new Thickness(6, 0, 6, 0);
                row.Margin = new Thickness(-6, 0, -6, 0);
                rows.Add(UI.Id(row, "look|" + s[0]));
            }
            Glass g = UI.Card(UI.Stack(2, rows.ToArray()), 14);
            g.VerticalAlignment = VerticalAlignment.Stretch;
            return g;
        }

        private Glass RemovedCard()
        {
            DiskState d = engine.Disk;
            var rows = new List<UIElement> { UI.Columns(new double[] { -1, 0 }, UI.Heavy(UI.Text("Removed with Boost", 14)), UI.Text(d.Removed == 0 ? "" : Format.Bytes(d.Removed), 13, null, true)) };
            foreach (Cleaned c in d.Log.AsEnumerable().Reverse().Take(5))
            {
                Grid line = UI.Columns(new double[] { -1, 0 }, UI.Stack(0, UI.Medium(UI.Text(c.What, 12)), UI.Text(Format.Ago(DateTime.UtcNow - c.When) + " ago" + (c.ToBin ? ", moved to the Recycle Bin" : ""), 11, Look.Quiet)), UI.Text(Format.Bytes(c.Bytes), 12, Look.Quiet));
                line.Margin = new Thickness(0, 6, 0, 0);
                rows.Add(line);
            }
            if (d.Log.Count == 0) rows.Add(UI.Wrapped("Nothing yet. Every clean is listed here, with what went and how much it was.", 12, Look.Quiet));
            Glass g = UI.Card(UI.Stack(6, rows.ToArray()), 14);
            g.VerticalAlignment = VerticalAlignment.Stretch;
            return g;
        }

        private static string CacheSign(string id)
        {
            switch (id)
            {
                case "trash": return Sign.Bin;
                case "browsers": return Sign.Globe;
                case "inside-apps": return Sign.Grid;
                case "temp": return Sign.File;
                case "npx": case "python": return Sign.Shell;
                case "go": case "go-modules": case "hooks": return Sign.Nodes;
                case "nuget": case "nuget-http": return Sign.Layers;
                case "gradle": case "rust": return Sign.Hammer;
                case "test-browsers": return Sign.Window;
                case "shaders": return Sign.Monitor;
                case "crash-dumps": return Sign.Warning;
                default: return Sign.Box;
            }
        }

        private Grid Caches(StackPanel content, DiskState d, Key scan, out Action refresh)
        {
            TextBlock sub;
            refresh = delegate { };
            if (d.Caches.Count == 0)
            {
                content.Children.Add(Header("Caches", Sections[1][4] + ".", scan, out sub));
                content.Children.Add(Nothing(Sign.Seal, "Nothing to clean", "No caches large enough to bother with."));
                return null;
            }
            ulong held = DiskState.Sum(d.Caches.Where(c => c.Caution == null).Select(c => c.HeldBytes));
            content.Children.Add(Header(Format.Bytes(d.CacheBytes) + " to look through", d.SafeBytes > 0 ? Format.Bytes(d.SafeBytes) + " of it comes back by itself when needed." + (held > 0 ? " Another " + Format.Bytes(held) + " does too, but is in use now." : "") : "Read the orange notes before you remove these.", scan, out sub));
            var items = d.Caches.Select(c => new BoardItem { Id = c.Id, Name = c.Name, Detail = c.Detail, Caution = c.Caution, Note = c.HeldBytes == 0 ? null : Format.Bytes(c.HeldBytes) + " in use by " + c.HeldBy + " stays", Bytes = c.Bytes, Fixed = c.Bytes == 0, Sign = CacheSign(c.Id), Path = c.IsBin ? null : c.Paths.FirstOrDefault() }).ToList();
            Func<List<CleanupTarget>> chosen = () => d.Caches.Where(c => d.Ticked.Contains(c.Id) && c.Bytes > 0).ToList();
            Action board = Board(content, items, "Mint", i => d.Ticked.Contains(i.Id), (i, on) => { if (on) d.Ticked.Add(i.Id); else d.Ticked.Remove(i.Id); }, null), bar, every;
            Key safe = UI.Tip(UI.Pill(null, "Choose Safe", () => { d.Ticked.Clear(); d.Ticked.UnionWith(d.Caches.Where(c => c.Caution == null && c.Bytes > 0).Select(c => c.Id)); update(); }, false, 28), "Only what comes back by itself");
            Key both = AllOrNone(() => chosen().Count == items.Count(i => !i.Fixed), on => { d.Ticked.Clear(); if (on) d.Ticked.UnionWith(items.Where(i => !i.Fixed).Select(i => i.Id)); }, out every);
            Grid actions = BoardBar(UI.Row(8, safe, both), "Click what you want to remove", "Remove…", Sign.Bin, () => ConfirmClean(chosen()), () => Total(chosen().Select(c => c.Bytes)), out bar);
            string about = sub.Text;
            refresh = board + bar + every + (() => sub.Text = d.Progress ?? about);
            return actions;
        }

        private void ConfirmClean(List<CleanupTarget> rows)
        {
            if (rows.Count == 0) return;
            List<string> care = rows.Where(r => r.Caution != null).Select(r => r.Name + ": " + char.ToLowerInvariant(r.Caution[0]) + r.Caution.Substring(1) + ".").ToList();
            Ask("Delete " + Format.Bytes(DiskState.Sum(rows.Select(r => r.Bytes))) + "?",
                string.Join(", ", rows.Select(r => r.Name)) + ". This does not go to the Recycle Bin and cannot be undone. What is in use stays." + (care.Count == 0 ? "" : "\n\n" + string.Join("\n", care)),
                "Delete", () => engine.Disk.Clean(rows));
        }

        private Grid Items(StackPanel content, DiskState d, Key scan, List<DiskItem> items, out Action refresh)
        {
            string[] here = Sections.First(s => s[0] == section);
            ulong sum = DiskState.Sum(items.Select(i => i.Bytes));
            var tools = new List<UIElement>();
            string title, about;
            Glass none;
            Key folders = null;
            if (section == "projects")
            {
                tools.Add(Rule("Untouched for", new[] { 30, 60, 90, 180 }, v => v + " days", d.IdleDays, "idleDays"));
                folders = UI.Dot(Sign.FolderPlus, "Folders to look in", () => UI.Drop(folders, FolderChoices()), 30, 14);
                tools.Add(folders);
                title = Format.Bytes(sum) + " in old builds";
                about = "Build folders in projects you have left alone. Your code stays, and the next build makes them again.";
                none = Nothing(Sign.Hammer, "No old builds", "No project left alone for " + d.IdleDays + " days has a build folder.");
            }
            else if (section == "large")
            {
                tools.Add(Rule("At least", new[] { 50, 100, 500, 1000 }, v => v == 1000 ? "1 GB" : v + " MB", d.LargeMegabytes, "largeMB"));
                title = Format.Bytes(sum) + " in large files";
                about = "The biggest files in your own folders. Only you know which ones matter.";
                none = Nothing(Sign.File, "No large files", "Nothing in Downloads, Desktop, Documents, Music, Pictures or Videos is over " + d.LargeMegabytes + " MB.");
            }
            else
            {
                title = Format.Bytes(sum) + " in AI models";
                about = "Using a removed model again means downloading it again. Ollama models share files, so each size is what removing that one frees.";
                none = Nothing(Sign.Chip, "No AI models", "Boost looks where Ollama, Hugging Face and LM Studio keep what they download.");
            }
            tools.Add(scan);
            TextBlock sub;
            content.Children.Add(Header(items.Count == 0 ? here[2] : title, items.Count == 0 ? here[4] + "." : about, UI.Row(8, tools.ToArray()), out sub));
            sub.TextWrapping = TextWrapping.Wrap;
            sub.Margin = new Thickness(0, 0, 16, 0);
            refresh = delegate { };
            if (items.Count == 0) { content.Children.Add(none); return null; }
            Func<List<DiskItem>> chosen = () => items.Where(i => d.Ticked.Contains(i.Path)).ToList();
            Action board = Board(content, items.Select(i => new BoardItem { Id = i.Path, Name = i.Name, Detail = i.Detail, Bytes = i.Bytes, Path = i.Path, Help = i.Path, Sign = here[1] }).ToList(), here[3], i => d.Ticked.Contains(i.Id), (i, on) => { if (on) d.Ticked.Add(i.Id); else d.Ticked.Remove(i.Id); }, null), bar, every;
            Key both = AllOrNone(() => chosen().Count == items.Count, on => { d.Ticked.Clear(); if (on) d.Ticked.UnionWith(items.Select(i => i.Path)); }, out every);
            Grid actions = BoardBar(both, "Click what you want to move", "Move to Recycle Bin…", Sign.Bin, () =>
            {
                List<DiskItem> go = chosen();
                Ask("Move " + Format.Count(go.Count, "item", "items") + " to the Recycle Bin?", string.Join(", ", go.Take(5).Select(i => i.Name)) + (go.Count > 5 ? " and " + (go.Count - 5) + " more" : "") + ". That is " + Format.Bytes(DiskState.Sum(go.Select(i => i.Bytes))) + ". You can put it back from there. The space is free once you empty it.", "Move", () => d.Recycle(go));
            }, () => Total(chosen().Select(i => i.Bytes)), out bar);
            refresh = board + bar + every;
            return actions;
        }
        internal List<UI.Item> FolderChoices()
        {
            var all = new List<UI.Item> { new UI.Item("Add Folder…", AddFolder, Sign.FolderPlus) };
            foreach (string r in engine.Disk.ExtraRoots) { string root = r; all.Add(new UI.Item("Stop Looking in " + System.IO.Path.GetFileName(root), () => { engine.Disk.DropRoot(root); engine.Disk.Scan(); Show(tab); }, Sign.Close)); }
            return all;
        }

        private string appSearch = "", appSort = "Size";
        private void AppsBoard(StackPanel content, DiskState d, Key scan)
        {
            TextBlock sub;
            var field = new TextBox { Text = appSearch, Background = Brushes.Transparent, BorderThickness = new Thickness(0), Foreground = Look.Ink, CaretBrush = Look.Ink, FontSize = 12, Width = 120, VerticalAlignment = VerticalAlignment.Center };
            AutomationProperties.SetName(field, "Search installed apps");
            TextBlock hint = UI.Hint("Search", 12);
            hint.Margin = new Thickness(3, 0, 0, 0);
            hint.Visibility = appSearch == "" ? Visibility.Visible : Visibility.Collapsed;
            var both = new Grid();
            both.Children.Add(hint);
            both.Children.Add(field);
            string[] orders = { "Size", "Name" };
            Key order = Choice("Sort by", new[] { 0, 1 }, v => orders[v], Array.IndexOf(orders, appSort), v => { appSort = orders[v]; Show(tab); });
            content.Children.Add(Header(Format.Count(d.Apps.Count, "app", "apps"), "Click one to open its own uninstaller. Sizes are the makers' figures, and apps from the Store are in Windows Settings.", UI.Row(8, UI.Capsule(UI.Row(7, UI.Icon(Sign.Search, 11, Look.Quiet), both), 28, new Thickness(11, 0, 11, 0)), order, scan), out sub));
            sub.TextWrapping = TextWrapping.Wrap;
            sub.Margin = new Thickness(0, 0, 16, 0);
            var board = new StackPanel();
            Action fill = () =>
            {
                board.Children.Clear();
                List<Installed> shown = d.Apps.Where(a => a.Name.IndexOf(appSearch, StringComparison.CurrentCultureIgnoreCase) >= 0).ToList();
                if (shown.Count == 0) { board.Children.Add(d.Apps.Count == 0 ? Nothing(Sign.Apps, "No apps found", "Windows lists no installed apps here.") : Nothing(Sign.Search, "No matches for “" + appSearch + "”", "Try a shorter name.")); return; }
                Board(board, shown.Select(a => new BoardItem { Id = a.Id + "|" + a.Name, Name = a.Name, Detail = a.Publisher, Bytes = a.Bytes, Sign = Sign.Apps, Picture = AppIcons.For(a.Icon) }).ToList(), "Sky", null, null, i =>
                {
                    Installed app = d.Apps.FirstOrDefault(a => a.Id + "|" + a.Name == i.Id);
                    if (app != null) Ask("Uninstall " + app.Name + "?", "This opens " + app.Name + "'s own uninstaller, which takes it from there.", "Open Uninstaller", () => d.Uninstall(app));
                });
                if (appSort == "Name") SortRows(board);
                Gap(board, 14);
            };
            field.TextChanged += (s, e) => { appSearch = field.Text; hint.Visibility = appSearch == "" ? Visibility.Visible : Visibility.Collapsed; fill(); Settle(false); };
            fill();
            content.Children.Add(board);
        }
        /// <summary>The map goes by size, which is its point. The list under it can go by name.</summary>
        private static void SortRows(StackPanel board)
        {
            var list = (StackPanel)((Border)((Glass)board.Children[board.Children.Count - 1]).Child).Child;
            List<UIElement> all = list.Children.Cast<UIElement>().ToList();
            List<UIElement> rules = all.Where(e => e is Border).ToList();
            List<Key> keys = all.OfType<Key>().OrderBy(k => AutomationProperties.GetName(k), StringComparer.CurrentCultureIgnoreCase).ToList();
            list.Children.Clear();
            for (int i = 0; i < keys.Count; i++) { if (i > 0) list.Children.Add(rules[i - 1]); list.Children.Add(keys[i]); }
        }

        // What belongs to Boost Pro

        internal sealed class LockedScreen { public string Id, Title, Sign, Line; public string[] Points; public bool InSide; }
        /// <summary>In the words of the Mac app. Boost Pro is made for the Mac, and only what it does there today is named.</summary>
        internal static readonly LockedScreen[] Locked = {
            new LockedScreen { Id = "live", Title = "Live", Sign = Sign.Pulse, InSide = true, Line = "Heat, fans, battery and network, as they happen.", Points = new[] { "Heat as a chart, every second", "Fan control, with a curve of your own", "Smooth fan changes, at your pace", "What uses the processor and graphics", "Power and network, app by app", "The same in the menu bar" } },
            new LockedScreen { Id = "battery", Title = "Battery", Sign = Sign.Battery, InSide = true, Line = "How worn it is, what it gives, and where it goes.", Points = new[] { "Charge limit from 20% to 95%", "Discharge while plugged in", "Pause charging when hot", "Calibration, done for you", "Limits on a schedule", "Level, heat and power over a week" } },
            new LockedScreen { Id = "look-back", Title = "Look Back", Sign = Sign.Past, InSide = true, Line = "What your Mac was doing at any time in the last two weeks.", Points = new[] { "The day as a dial", "Which apps held the memory", "Slow moments, marked", "Your week in one page", "The app behind most trouble", "Two weeks, kept on this Mac" } },
            new LockedScreen { Id = "health", Title = "Health", Sign = Sign.Health, InSide = true, Line = "Protection, hardware and upkeep, checked, with what to do.", Points = new[] { "Up to 20 checks in one go", "Encryption, firewall and updates", "Battery and drive wear", "What to do about each problem", "Crashes of the last 30 days", "An alert when it runs hot" } },
            new LockedScreen { Id = "safety", Title = "Safety", Sign = Sign.Shield, InSide = true, Line = "Known malware and odd behavior on this Mac, with the evidence.", Points = new[] { "Apple's own malware rules, run on demand", "Who made each app, and if it was changed", "Startup items and programs that hide", "Browser extensions that read every page", "New apps and downloads, checked at once", "Check a file, link or message for scams" } },
            new LockedScreen { Id = "startup", Title = "Startup", Sign = Sign.Power, InSide = true, Line = "Everything that starts by itself, and which app put it there.", Points = new[] { "Every background program", "The app each one belongs to", "When it starts, and if it runs", "Switch it off, and back on", "The system's own, with a password", "Leftovers of deleted apps" } },
            new LockedScreen { Id = "ports", Title = "Ports", Sign = Sign.Nodes, InSide = true, Line = "Which app is listening for connections, and on which port.", Points = new[] { "Every open port, with its app", "What your network can reach", "What stays on this Mac", "Open a port in the browser", "Stop the one in the way" } },
            new LockedScreen { Id = "drive", Title = "Drive", Sign = Sign.Disk, Line = "What the drive is doing now, and how worn it is.", Points = new[] { "Read and write speed, live", "Total written and read", "Temperature and life left", "Hours running and power cycles", "Eject external disks", "The same in the menu bar" } },
            new LockedScreen { Id = "duplicates", Title = "Duplicates", Sign = Sign.Copy, Line = "Files you have more than once, and what the extra copies take.", Points = new[] { "Compares contents, not names", "Looks in the folders you choose", "A preview of each file", "Selects the extra copies for you", "One copy always stays" } },
            new LockedScreen { Id = "docker", Title = "Docker", Sign = Sign.Box, Line = "What Docker keeps on your disk, and what can go.", Points = new[] { "Images, containers, build cache", "Unused space, measured by Docker", "Your databases are never cleared", "Asks before anything goes" } },
        };

        private void LockedPage(string id, FrameworkElement above = null)
        {
            LockedScreen l = Locked.First(x => x.Id == id);
            StackPanel badge = UI.Row(5, UI.Icon(Sign.Lock, 9, Brushes.Black), UI.Heavy(UI.Text("Boost Pro", 11.5, Brushes.Black)));
            var pro = new Border { Child = badge, Height = 24, Padding = new Thickness(9, 0, 11, 1), CornerRadius = new CornerRadius(Look.Round(24)), Background = Look.BrandFill, HorizontalAlignment = HorizontalAlignment.Left };
            var points = new List<UIElement>();
            foreach (string p in l.Points)
            {
                TextBlock words = UI.Wrapped(p, 13);
                words.Margin = new Thickness(9, 0, 0, 0);
                points.Add(UI.Columns(new double[] { 0, -1 }, UI.Icon(Sign.Check, 10, Look.Brand, 2.8), words));
            }
            StackPanel left = UI.Stack(12, pro, UI.Stack(4, UI.Heavy(UI.Text(l.Title, 30)), UI.Wrapped(l.Line, 14, Look.Quiet)), UI.Stack(9, points.ToArray()),
                UI.Wrapped("Boost Pro is a separate app for the Mac, and not on sale yet. There is none for Windows, where some of this is not possible. Everything else in Boost stays free.", 12, Look.Quiet));
            left.Width = 270;

            var example = new Grid { MaxWidth = 400, MaxHeight = 300, Margin = new Thickness(32, 0, 0, 0) };
            ImageSource picture = AppIcons.Example(id);
            if (picture != null) example.Children.Add(new Border { Width = 400, Height = 300, CornerRadius = new CornerRadius(Look.Medium), Background = new ImageBrush(picture) { Stretch = Stretch.UniformToFill } });
            else
            {
                // No picture of this one: rows of a list, out of focus.
                var fake = new StackPanel { Margin = new Thickness(20) };
                for (int i = 0; i < 6; i++) fake.Children.Add(new Border { Height = 28, Margin = new Thickness(0, 0, 20 * (i * 7 % 5), 12), CornerRadius = new CornerRadius(8), Background = Look.NamedFill(new[] { "Sky", "Mint", "Violet" }[i % 3], 0.35), HorizontalAlignment = HorizontalAlignment.Stretch });
                example.Children.Add(new Border { Width = 400, Height = 270, CornerRadius = new CornerRadius(Look.Medium), Background = Look.Tint(0.05), ClipToBounds = true, Child = new Border { Child = fake, Effect = new System.Windows.Media.Effects.BlurEffect { Radius = 14 } } });
            }
            var disc = new Border { Width = 52, Height = 52, CornerRadius = new CornerRadius(26), Background = Look.Card, Child = UI.At(UI.Icon(Sign.Lock, 18), HorizontalAlignment.Center), HorizontalAlignment = HorizontalAlignment.Center };
            var tag = new Border { Child = UI.Medium(UI.Text("Example", 11)), Background = Look.Card, CornerRadius = new CornerRadius(8), Padding = new Thickness(8, 2, 8, 3), HorizontalAlignment = HorizontalAlignment.Center };
            StackPanel over = UI.Stack(8, disc, tag);
            over.VerticalAlignment = VerticalAlignment.Center;
            example.Children.Add(over);
            Glass card = UI.Card(UI.Columns(new double[] { 0, -1 }, left, new Viewbox { Child = example, StretchDirection = StretchDirection.DownOnly }), 28);
            card.HorizontalAlignment = HorizontalAlignment.Center;
            card.MaxWidth = 760;
            StackPanel foot = UI.At(UI.Row(8, UI.Text("You can hide these in Settings.", 12, Look.Quiet), UI.Pill(null, "Open Settings", () => { group = "general"; Show("settings"); }, false, 24)), HorizontalAlignment.Center);
            StackPanel content = UI.Stack(14, card, foot);
            SetPage(content, null, above);
            content.VerticalAlignment = VerticalAlignment.Center;
        }
    }
}
