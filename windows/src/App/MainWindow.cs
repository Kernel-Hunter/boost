using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shell;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Boost
{
    /// <summary>Signs that are in the icon fonts of both Windows 10 and 11.</summary>
    internal static class Sign
    {
        public const string Memory = "\uE950", Moon = "\uE708", Disk = "\uEDA2", Settings = "\uE713", Bolt = "\uE945", Search = "\uE721", Sun = "\uE706", Palette = "\uE790",
            Pulse = "\uE9D9", Monitor = "\uE7F4", Gauge = "\uEC4A", Pie = "\uEB05", Layers = "\uE81E", Pause = "\uE769", Play = "\uE768", Close = "\uE711", Pin = "\uE718", Pinned = "\uE840",
            Refresh = "\uE72C", Bin = "\uE74D", Box = "\uE7B8", Tool = "\uE90F", File = "\uE7C3", Robot = "\uE99A", Apps = "\uE71D", Grid = "\uE80A", Globe = "\uE774", Net = "\uE968",
            Shell = "\uE756", Copy = "\uE8C8", Power = "\uE7E8", Folder = "\uE838", Down = "\uE74B", Chip = "\uE964", Info = "\uE946", Minimize = "\uE921", Maximize = "\uE922", Restore = "\uE923", X = "\uE8BB";
        public static readonly string[] All = typeof(Sign).GetFields().Where(f => f.IsLiteral).Select(f => (string)f.GetRawConstantValue()).ToArray();
    }

    public sealed class MainWindow : Window
    {
        private readonly Engine engine;
        private readonly Grid root = new Grid();
        private readonly Border page = new Border();
        private readonly DispatcherTimer toastTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(7) };
        private Border toast;
        private Grid overlay;
        private string tab = "memory", section = "overview", search = "", sort = "Memory";
        private TimeSpan range = TimeSpan.FromHours(24);
        private Action update = delegate { };
        private Action chrome = delegate { };
        private bool told;

        public MainWindow(Engine engine)
        {
            this.engine = engine;
            Title = "Boost";
            Width = 1180; Height = 800; MinWidth = 940; MinHeight = 600;
            // A laptop at 200% has less room than that.
            Rect area = SystemParameters.WorkArea;
            Width = Math.Min(Width, area.Width); Height = Math.Min(Height, area.Height);
            MinWidth = Math.Min(MinWidth, area.Width); MinHeight = Math.Min(MinHeight, area.Height);
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            FontFamily = UI.Font;
            UseLayoutRounding = true;
            Icon = AppIcons.Boost;
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
            Resources[typeof(ScrollBar)] = UI.ThinScroll;
            WindowChrome.SetWindowChrome(this, new WindowChrome { CaptionHeight = 56, ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0, 0, 0, 1), CornerRadius = new CornerRadius(0), UseAeroCaptionButtons = false });
            Content = root;
            engine.IsVisible = () => IsVisible && WindowState != WindowState.Minimized;
            engine.IsActive = () => IsActive;
            engine.Updated += () => { if (IsVisible) { chrome(); update(); } };
            engine.Changed += () => { if (IsVisible) Show(tab); };
            engine.Said += Toast;
            toastTimer.Tick += (s, e) => HideToast();
            StateChanged += (s, e) => { root.Margin = new Thickness(WindowState == WindowState.Maximized ? 7 : 0); chrome(); };
            SourceInitialized += (s, e) =>
            {
                int round = 2;      // Windows 11 rounds the corners when asked, and 10 ignores this.
                Native.DwmSetWindowAttribute(new WindowInteropHelper(this).Handle, 33, ref round, 4);
            };
            // Switched on or off while Boost is open. The colours follow a moment later.
            if (!engine.Sample) SystemParameters.StaticPropertyChanged += (s, e) => { if (e.PropertyName == "HighContrast") Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, new Action(Build)); };
            Build();
        }

        public void Bring()
        {
            if (!IsVisible) Show();
            if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
            Show(tab);
            if (!engine.Sample) Activate();
            engine.Refresh();
            engine.CheckStrays();
        }

        public void Open(string where, string part = null) { if (part != null) section = part; tab = where; Bring(); }

        /// <summary>Closing the window leaves Boost by the clock, and the first time it says so.</summary>
        protected override void OnClosing(System.ComponentModel.CancelEventArgs e)
        {
            base.OnClosing(e);
            if (engine.Sample || Program.Quitting) return;
            e.Cancel = true;
            Hide();
            if (engine.Settings.On("toldTray") || told) return;
            told = true;
            engine.Settings.Set("toldTray", true);
            engine.Say(null);
        }

        // MARK: Frame

        private void SetLook(string key, string value) { engine.Settings.Set(key, value); Build(); }

        public void Build()
        {
            root.Children.Clear();
            root.RowDefinitions.Clear();
            root.ColumnDefinitions.Clear();
            Background = Look.Solid(Look.Ground);
            root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(212) });
            root.ColumnDefinitions.Add(new ColumnDefinition());
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(56) });
            root.RowDefinitions.Add(new RowDefinition());
            page.IsEnabled = true;
            if (!Look.Matte && Look.Contrast() == null)
            {
                var silk = new Image { Source = Look.Silk(), Stretch = Stretch.UniformToFill };
                Grid.SetColumnSpan(silk, 2);
                Grid.SetRowSpan(silk, 2);
                root.Children.Add(silk);
            }
            var side = new ContentControl();
            Grid.SetRowSpan(side, 2);
            root.Children.Add(side);
            var top = new ContentControl { Margin = new Thickness(8, 0, 0, 0) };
            Grid.SetColumn(top, 1);
            root.Children.Add(top);
            page.Child = null;
            Grid.SetColumn(page, 1);
            Grid.SetRow(page, 1);
            root.Children.Add(page);
            toast = null;
            overlay = null;
            Show(tab);
        }

        private void Show(string where)
        {
            if (where != tab) { search = ""; }
            tab = where;
            var focused = FocusManager.GetFocusedElement(this) as FrameworkElement;
            string focus = focused == null || !root.IsAncestorOf(focused) ? null : KeyOf(focused);
            int caret = focused is TextBox ? ((TextBox)focused).CaretIndex : 0;
            double at = Scroller == null ? 0 : Scroller.VerticalOffset;
            object same = page.Tag;
            page.Tag = tab + section;
            BuildSide();
            BuildTop();
            update = delegate { };
            switch (tab)
            {
                case "memory": MemoryPage(); break;
                case "strays": StrayPage(); break;
                case "disk": DiskPage(); break;
                default: SettingsPage(); break;
            }
            update();
            // The same screen again after an action: stay where the person was.
            if (Equals(same, page.Tag) && Scroller != null) Scroller.ScrollToVerticalOffset(at);
            if (!string.IsNullOrEmpty(focus) && overlay == null) FocusOn(focus, caret);
        }

        /// <summary>
        /// Says which part it is, in this drawing of the screen and the next. By name alone,
        /// the focus could land on a button that does the same to something else.
        /// </summary>
        internal static string KeyOf(DependencyObject part)
        {
            string id = AutomationProperties.GetAutomationId(part);
            return string.IsNullOrEmpty(id) ? AutomationProperties.GetName(part) : id;
        }

        internal bool FocusOn(string key, int caret)
        {
            root.UpdateLayout();
            var c = Below(root).OfType<Control>().FirstOrDefault(x => x.IsVisible && x.IsEnabled && KeyOf(x) == key);
            if (c == null) return false;
            // Both: the second does nothing while another program is in front.
            FocusManager.SetFocusedElement(this, c);
            if (IsActive) c.Focus();
            if (c is TextBox) ((TextBox)c).CaretIndex = caret;
            return true;
        }

        /// <summary>Every part below this one. A new screen has new parts, and the one with the same name takes the focus over.</summary>
        internal static IEnumerable<DependencyObject> Below(DependencyObject at)
        {
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(at); i++)
            {
                DependencyObject child = VisualTreeHelper.GetChild(at, i);
                yield return child;
                foreach (DependencyObject d in Below(child)) yield return d;
            }
        }

        private ScrollViewer Scroller;

        /// <summary>A page that scrolls, with a bar of actions that does not.</summary>
        private void SetPage(UIElement content, UIElement bar)
        {
            var g = new Grid();
            g.RowDefinitions.Add(new RowDefinition());
            g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            Scroller = new ScrollViewer { Content = content, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(8, 0, 8, 12), Focusable = false };
            // The room of a bar that is not there is kept, so nothing moves when it comes.
            ScrollViewer scroller = Scroller;
            scroller.ScrollChanged += (s, e) =>
            {
                double right = scroller.ComputedVerticalScrollBarVisibility == Visibility.Visible ? 8 : 18;
                if (scroller.Padding.Right != right) scroller.Padding = new Thickness(8, 0, right, 12);
            };
            g.Children.Add(Scroller);
            if (bar != null)
            {
                Border b = UI.Card(bar, 10);
                b.Margin = new Thickness(8, 0, 18, 14);
                Grid.SetRow(b, 1);
                g.Children.Add(b);
            }
            page.Child = g;
        }

        private void BuildSide()
        {
            var nav = new StackPanel();
            StackPanel logo = UI.Row(9, new Image { Source = AppIcons.Boost, Width = 34, Height = 34 }, UI.Text("Boost", 17, null, true));
            logo.Margin = new Thickness(6, 14, 0, 18);
            nav.Children.Add(logo);
            TextBlock appCount, strayCount;
            nav.Children.Add(Nav("memory", Sign.Memory, "Memory", out appCount));
            nav.Children.Add(Nav("strays", Sign.Moon, "Left Running", out strayCount));
            TextBlock none;
            nav.Children.Add(Nav("disk", Sign.Disk, "Disk Space", out none));

            TextBlock percent = UI.Text("", 12, null, true);
            var bar = new Meterbar(Look.Brand) { Margin = new Thickness(0, 9, 0, 0) };
            Border memory = UI.Card(UI.Stack(0, UI.Columns(new double[] { -1, 0 }, UI.Text("Memory", 12, Look.Quiet), percent), bar), 12, Look.Contrast() == null ? Look.Faint : null);
            bar.Margin = new Thickness(0, 9, 0, 0);
            memory.Margin = new Thickness(0, 10, 0, 0);
            var bottom = new StackPanel { VerticalAlignment = VerticalAlignment.Bottom };
            bottom.Children.Add(Nav("settings", Sign.Settings, "Settings", out none));
            bottom.Children.Add(memory);

            var both = new Grid();
            both.Children.Add(nav);
            both.Children.Add(bottom);
            Border side = UI.Card(both, 8);
            side.CornerRadius = new CornerRadius(18);
            side.Margin = new Thickness(10);
            ((ContentControl)root.Children.OfType<ContentControl>().First()).Content = side;
            chrome = () =>
            {
                Memory(percent, bar);
                Badge(appCount, engine.Items.Count(i => i.Category == Category.App));
                Badge(strayCount, engine.StrayList.Count);
                if (maximize != null) maximize.Text = WindowState == WindowState.Maximized ? Sign.Restore : Sign.Maximize;
            };
            chrome();
        }

        private void Memory(TextBlock percent, Meterbar bar)
        {
            percent.Text = Percent(engine.Memory.Pressure);
            bar.Set(engine.Memory.Pressure, LevelBrush());
        }
        private static void Badge(TextBlock t, int n) { t.Text = n.ToString(); ((UIElement)t.Parent).Visibility = n > 0 ? Visibility.Visible : Visibility.Collapsed; }
        private Brush LevelBrush() { return engine.Memory.Level == MemoryLevel.Easy ? Look.Brand : Look.Named(engine.Memory.Level == MemoryLevel.Busy ? "Amber" : "Coral"); }
        private static string Percent(double v) { return Math.Round(v * 100) + "%"; }

        private Button Nav(string id, string sign, string label, out TextBlock count)
        {
            bool on = tab == id;
            Brush ink = on ? Look.Paper : Look.Quiet;
            count = UI.Text("", 11, ink, true);
            var badge = new Border { Child = count, Background = Look.Solid(Colors.Gray, 0.25), CornerRadius = new CornerRadius(6), Padding = new Thickness(6, 1, 6, 2), VerticalAlignment = VerticalAlignment.Center, Visibility = Visibility.Collapsed };
            Grid row = UI.Columns(new double[] { 28, -1, 0 }, UI.Icon(sign, 15, ink), UI.Text(label, 13.5, ink, true), badge);
            Button b = UI.Press(row, label, () => Show(id), 11);
            b.Height = 38;
            b.Padding = new Thickness(12, 0, 10, 0);
            b.Margin = new Thickness(0, 0, 0, 3);
            b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            b.Background = on ? Look.Ink : Brushes.Transparent;
            b.Foreground = ink;
            return b;
        }

        private TextBlock maximize;

        private void BuildTop()
        {
            string name = tab == "memory" ? "Memory" : tab == "strays" ? "Left Running" : tab == "disk" ? "Disk Space" : "Settings";
            StackPanel crumbs = UI.Row(8, UI.Text("Boost", 13, Look.Quiet), UI.Text("›", 13, Look.Quiet), UI.Text(name, 13, null, true));
            crumbs.IsHitTestVisible = false;

            var look = new StackPanel { Orientation = Orientation.Horizontal };
            look.Children.Add(Small(Sign.Sun, Look.Dark ? "Switch to light" : "Switch to dark", () => { Look.Dark = !Look.Dark; SetLook("dark", Look.Dark ? "1" : "0"); }));
            foreach (string a in new[] { "Mint", "Sky", "Violet", "Amber" })
            {
                string accent = a;
                var dot = new System.Windows.Shapes.Ellipse { Width = 11, Height = 11, Fill = Look.NamedFill(a, 1), Stroke = Look.Accent == a ? Look.Ink : null, StrokeThickness = 1.5 };
                if (Look.Accent == a) { dot.Width = 15; dot.Height = 15; }
                Button b = UI.Press(dot, a + " color", () => { Look.Accent = accent; SetLook("accent", accent); }, 12);
                b.Width = 25; b.Height = 26;
                look.Children.Add(b);
            }
            look.Children.Add(Small(Sign.Palette, "Themes", () => Show("settings")));
            var pill = new Border { Child = look, Background = Look.Card, BorderBrush = Look.Faint, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(17), Height = 34, Padding = new Thickness(5, 0, 5, 0), VerticalAlignment = VerticalAlignment.Center };

            Button free = UI.Pill(Sign.Bolt, engine.Busy ?? "Free Memory", engine.FreeMemory, true);
            free.IsEnabled = engine.Busy == null;
            free.ToolTip = "Asks idle apps for memory they are not using. Closes nothing.";
            free.VerticalAlignment = VerticalAlignment.Center;

            FrameworkElement find = null;
            if (tab == "memory")
            {
                var box = new TextBox { Text = search, Background = Brushes.Transparent, BorderThickness = new Thickness(0), Foreground = Look.Ink, CaretBrush = Look.Ink, FontSize = 13, Width = 120, VerticalAlignment = VerticalAlignment.Center };
                AutomationProperties.SetName(box, "Search apps");
                TextBlock hint = UI.Hint("Search apps");
                hint.Margin = new Thickness(3, 0, 0, 0);
                hint.Visibility = search.Length > 0 ? Visibility.Collapsed : Visibility.Visible;
                box.TextChanged += (s, e) => { search = box.Text; hint.Visibility = search.Length > 0 ? Visibility.Collapsed : Visibility.Visible; ordered = null; update(); };
                var both = new Grid();
                both.Children.Add(hint);
                both.Children.Add(box);
                find = new Border { Child = UI.Row(8, UI.Icon(Sign.Search, 13, Look.Quiet), both), Background = Look.Card, BorderBrush = Look.Faint, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(17), Height = 34, Padding = new Thickness(13, 0, 13, 0), VerticalAlignment = VerticalAlignment.Center };
                WindowChrome.SetIsHitTestVisibleInChrome(find, true);
            }

            maximize = UI.Icon(Sign.Maximize, 10);
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(6, 0, 0, 0) };
            buttons.Children.Add(Caption(UI.Icon(Sign.Minimize, 10), "Minimize", () => WindowState = WindowState.Minimized));
            buttons.Children.Add(Caption(maximize, "Maximize", () => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized));
            buttons.Children.Add(Caption(UI.Icon(Sign.X, 10), "Close", Close));
            StackPanel right = UI.Row(9, find, pill, free, buttons);
            root.Children.OfType<ContentControl>().ElementAt(1).Content = UI.Columns(new double[] { -1, 0 }, crumbs, right);
        }

        private static Button Small(string sign, string name, Action click)
        {
            Button b = UI.Press(UI.Icon(sign, 14, Look.Quiet), name, click, 13);
            b.Width = 30; b.Height = 26;
            b.ToolTip = name;
            return b;
        }
        private static Button Caption(UIElement icon, string name, Action click)
        {
            Button b = UI.Press(icon, name, click, 0);
            UI.Id(b, "window|" + name);
            b.Width = 42; b.Height = 56;
            b.Cursor = Cursors.Arrow;
            return b;
        }

        // MARK: Messages

        private void Toast(string message)
        {
            if (string.IsNullOrWhiteSpace(message) || !IsVisible) return;
            HideToast();
            TextBlock words = UI.Wrapped(message, 13, Look.Paper);
            toast = UI.Card(words, 13, Look.Ink);
            toast.MaxWidth = 560;
            toast.HorizontalAlignment = HorizontalAlignment.Center;
            toast.VerticalAlignment = VerticalAlignment.Bottom;
            toast.Margin = new Thickness(0, 0, 0, 84);
            Grid.SetColumn(toast, 1);
            Grid.SetRow(toast, 1);
            root.Children.Add(toast);
            // On the text, because a border is nothing to a screen reader, and said out
            // loud only when told that it changed.
            AutomationProperties.SetLiveSetting(words, AutomationLiveSetting.Polite);
            AutomationPeer peer = UIElementAutomationPeer.CreatePeerForElement(words);
            if (peer != null) peer.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
            toastTimer.Stop();
            toastTimer.Start();
        }
        private void HideToast() { toastTimer.Stop(); if (toast != null) root.Children.Remove(toast); toast = null; }

        /// <summary>A question over the window. The safe answer has the focus, and Escape gives it.</summary>
        private void Ask(string title, string body, string yes, Action act)
        {
            CloseQuestion();
            var from = FocusManager.GetFocusedElement(this) as FrameworkElement;
            asker = from == null ? null : KeyOf(from);
            Button no = UI.Pill(null, "Cancel", CloseQuestion);
            // The focus starts on Cancel, so this is how a screen reader comes to read the question.
            AutomationProperties.SetHelpText(no, title + " " + body);
            StackPanel buttons = UI.At(UI.Row(10, no, UI.Pill(null, yes, () => { CloseQuestion(); act(); }, true)), HorizontalAlignment.Right);
            TextBlock head = UI.Wrapped(title, 18);
            head.FontWeight = FontWeights.SemiBold;
            Border card = UI.Card(UI.Stack(14, head, UI.Wrapped(body, 13, Look.Quiet), buttons), 22, Look.Solid(((SolidColorBrush)Look.Card).Color));
            card.Width = 440;
            card.VerticalAlignment = VerticalAlignment.Center;
            card.HorizontalAlignment = HorizontalAlignment.Center;
            overlay = new Grid { Background = Look.Solid(Colors.Black, 0.55) };
            overlay.Children.Add(card);
            KeyboardNavigation.SetTabNavigation(overlay, KeyboardNavigationMode.Cycle);
            Grid.SetColumnSpan(overlay, 2);
            Grid.SetRowSpan(overlay, 2);
            // What lies behind cannot be reached either, by arrow keys or by a screen reader.
            foreach (UIElement behind in root.Children) if (behind != toast) behind.IsEnabled = false;
            root.Children.Add(overlay);
            no.Focus();
        }
        private string asker;
        private void CloseQuestion()
        {
            if (overlay == null) return;
            root.Children.Remove(overlay);
            overlay = null;
            foreach (UIElement behind in root.Children) behind.IsEnabled = true;
            if (!string.IsNullOrEmpty(asker)) FocusOn(asker, 0);
        }
        protected override void OnPreviewKeyDown(KeyEventArgs e)
        {
            if (e.Key == Key.Escape && overlay != null) { CloseQuestion(); e.Handled = true; }
            if (e.Key == Key.F5) { engine.Refresh(); engine.CheckStrays(); }
            base.OnPreviewKeyDown(e);
        }

        private static Grid Header(string title, string sub, UIElement right, out TextBlock subtitle)
        {
            subtitle = UI.Text(sub, 13, Look.Quiet);
            Grid g = UI.Columns(new double[] { -1, 0 }, UI.Stack(1, UI.Text(title, 26, null, true), subtitle), right);
            g.Margin = new Thickness(4, 4, 4, 14);
            return g;
        }

        // MARK: Memory

        private sealed class Tile
        {
            public Border Root;
            public TextBlock Value, Sub;
            public Meterbar Bar;
            public Tile(string sign, string title, int kind)
            {
                Brush ink = kind == 1 ? Look.Paper : kind == 2 ? Brushes.Black : Look.Ink, quiet = kind == 0 ? Look.Quiet : ink;
                Value = UI.Text("", 23, ink, true);
                Value.FontFamily = UI.Digits;
                Sub = UI.Text("", 11.5, quiet);
                Bar = new Meterbar(kind == 0 ? Look.Brand : ink) { Track = kind == 0 ? Look.Faint : Look.Solid(((SolidColorBrush)ink).Color, 0.18) };
                Root = UI.Card(UI.Stack(8, UI.Row(8, UI.Icon(sign, 15, kind == 0 ? Look.Brand : ink), UI.Text(title, 13, ink)), Value, Sub, Bar), 14, kind == 1 ? Look.Ink : kind == 2 ? Look.BrandFill : null);
                Root.Margin = new Thickness(0, 0, 10, 0);
            }
            public void Set(string value, string sub, double full) { Value.Text = value; Sub.Text = sub; Bar.Set(full); }
        }

        private static UniformGrid Tiles(params Tile[] tiles)
        {
            var g = new UniformGrid { Rows = 1, Margin = new Thickness(0, 0, -10, 12) };
            foreach (Tile t in tiles) g.Children.Add(t.Root);
            return g;
        }

        private static StackPanel CardHead(string sign, string title, out TextBlock sub)
        {
            sub = UI.Text("", 11.5, Look.Quiet);
            var mark = new Border { Child = UI.At(UI.Icon(sign, 15, Look.Brand), HorizontalAlignment.Center), Width = 32, Height = 32, CornerRadius = new CornerRadius(9), Background = Look.NamedFill(Look.Accent, 0.16) };
            return UI.Row(11, mark, UI.Stack(0, UI.Text(title, 14.5, null, true), sub));
        }

        private KeyValuePair<string, KeyValuePair<double, Brush>>[] Parts()
        {
            MemoryStats m = engine.Memory;
            Func<string, ulong, Brush, KeyValuePair<string, KeyValuePair<double, Brush>>> part = (n, v, b) => new KeyValuePair<string, KeyValuePair<double, Brush>>(n, new KeyValuePair<double, Brush>(v, b));
            Color ink = ((SolidColorBrush)Look.Ink).Color;
            return new[] { part("Apps", m.App, Look.Named("Mint")), part("Windows", m.Kernel, Look.Named("Sky")), part("Compressed", m.Compressed, Look.Named("Amber")),
                part("Cached", m.Cached, Look.Named("Violet")), part("Free", m.Free, Look.Solid(ink, 0.12)), part("Other", m.Other, Look.Solid(ink, 0.3)) };
        }

        private void MemoryPage()
        {
            held = running != null && (running.IsMouseOver || running.IsKeyboardFocusWithin) ? ordered : null;
            rows.Clear();
            ordered = null;
            TextBlock status;
            var dot = new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, VerticalAlignment = VerticalAlignment.Center };
            TextBlock headline = UI.Text("", 13, null, true);
            Border verdict = UI.Card(UI.Row(8, dot, headline), 9);
            verdict.CornerRadius = new CornerRadius(17);
            verdict.VerticalAlignment = VerticalAlignment.Center;
            Grid head = Header("Memory", "", verdict, out status);

            var use = new Tile(Sign.Memory, "Memory in use", 1);
            var cpu = new Tile(Sign.Chip, "Processor", 0);
            var gpu = new Tile(Sign.Monitor, "Graphics", 0);
            var full = new Tile(Sign.Gauge, "Memory full", 2);
            var disk = new Tile(Sign.Disk, "Disk used", 0);
            var findings = new StackPanel();
            string shown = null;

            Action charts = delegate { };
            UIElement middle = null;
            if (!Look.Simple)
            {
                TextBlock peak, paging, note;
                var trend = new Trend { Height = 178, Margin = new Thickness(0, 12, 0, 0) };
                var ranges = new StackPanel { Orientation = Orientation.Horizontal };
                foreach (int h in new[] { 2, 24, 168 })
                {
                    int hours = h;
                    bool on = range.TotalHours == h;
                    TextBlock t = UI.Text(h == 168 ? "7d" : h + "h", 12, on ? Look.Paper : Look.Quiet, true);
                    Button b = UI.Press(t, t.Text + " of history", () => { range = TimeSpan.FromHours(hours); Show(tab); }, 9);
                    b.Padding = new Thickness(9, 4, 9, 5);
                    if (on) b.Background = Look.Ink;
                    ranges.Children.Add(b);
                }
                Border one = UI.Card(UI.Stack(12, UI.Columns(new double[] { -1, 0 }, CardHead(Sign.Pulse, "Trend", out peak), ranges), trend), 15);

                var donut = new Donut { Width = 114, Height = 114 };
                TextBlock total = UI.At(UI.Text("", 20, null, true), HorizontalAlignment.Center);
                var ring = new Grid();
                ring.Children.Add(donut);
                ring.Children.Add(total);
                var legend = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
                var values = new List<TextBlock>();
                foreach (var p in Parts())
                {
                    TextBlock v = UI.Text("", 12, null, true);
                    v.FontFamily = UI.Digits;
                    values.Add(v);
                    Grid line = UI.Columns(new double[] { 14, -1, 0 }, new System.Windows.Shapes.Ellipse { Width = 7, Height = 7, Fill = p.Value.Value, HorizontalAlignment = HorizontalAlignment.Left }, UI.Text(p.Key, 12, Look.Quiet), v);
                    line.Height = 29;
                    legend.Children.Add(line);
                }
                Grid fills = UI.Columns(new double[] { 126, -1 }, UI.At(ring, HorizontalAlignment.Left), legend);
                Border two = UI.Card(UI.Stack(12, CardHead(Sign.Pie, "What fills it", out paging), fills), 15);

                var biggest = new StackPanel();
                Border three = UI.Card(UI.Stack(12, CardHead(Sign.Layers, "Biggest apps", out note), biggest), 15);
                note.Text = "With their helpers";
                one.Margin = two.Margin = new Thickness(0, 0, 10, 0);
                Grid g = UI.Columns(new double[] { -1.2, -1.1, -1.2 }, one, two, three);
                g.Margin = new Thickness(0, 0, 0, 12);
                middle = g;
                charts = () =>
                {
                    int[] points = engine.History.Points(range, DateTime.UtcNow, 24);
                    trend.Set(points, range.TotalHours == 168 ? "7 days ago" : range.TotalHours + " hours ago");
                    peak.Text = points.Max() < 0 ? "Starts filling now" : "Peak " + points.Max() + "%";
                    var parts = Parts();
                    donut.Set(parts.Select(p => p.Value));
                    total.Text = Math.Round(engine.Memory.Total / 1073741824.0) + " GB";
                    for (int i = 0; i < parts.Length; i++) values[i].Text = (parts[i].Value.Key / 1073741824.0).ToString("0.0", System.Globalization.CultureInfo.InvariantCulture);
                    paging.Text = engine.Memory.PageFileUsed == 0 ? "Nothing in the page file" : Format.Bytes(engine.Memory.PageFileUsed) + " in the page file";
                    var top = engine.Items.Where(i => i.Category != Category.System).OrderByDescending(i => i.Bytes).Take(5).ToList();
                    biggest.Children.Clear();
                    foreach (AppItem i in top)
                    {
                        var bar = new Meterbar(i == top[0] ? Look.Peak : Look.Brand) { Margin = new Thickness(8, 0, 8, 0) };
                        bar.Set((double)i.Bytes / Math.Max(1, top[0].Bytes));
                        TextBlock size = UI.At(UI.Text(Format.Bytes(i.Bytes), 12, null, true), HorizontalAlignment.Right);
                        size.FontFamily = UI.Digits;
                        Grid line = UI.Columns(new double[] { 28, -1.1, -1, 66 }, UI.At(AppImage(i, 19), HorizontalAlignment.Left), UI.Text(i.Name, 13, null, true), bar, size);
                        line.Height = 35;
                        biggest.Children.Add(line);
                    }
                };
            }

            // The list of what is running.
            var sorts = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            foreach (string s in new[] { "Memory", "Processor", "Name" })
            {
                string by = s;
                Button b = UI.Press(UI.Text(s, 12, sort == s ? Look.Paper : Look.Quiet, true), "Sort by " + s, () => { sort = by; Show(tab); }, 9);
                b.Padding = new Thickness(10, 4, 10, 5);
                if (sort == s) b.Background = Look.Ink;
                sorts.Children.Add(b);
            }
            Grid listHead = UI.Columns(new double[] { -1, 0 }, UI.Stack(0, UI.Text("Running now", 15, null, true), UI.Text("Tick what you want to pause or close", 12, Look.Quiet)), sorts);
            listHead.Margin = new Thickness(16, 13, 12, 11);
            StackPanel list = running = new StackPanel();
            Border card = UI.Card(UI.Stack(0, listHead, list), 0);

            TextBlock chosen = UI.Text("", 13.5, null, true), hint = UI.Text("Pausing is reversible. Closing is not.", 11.5, Look.Quiet);
            Button pause = UI.Pill(Sign.Pause, "Pause", () => engine.Pause(engine.Ticked));
            // Two, so that the word says whether it is about the ticked ones or all of them.
            Button resume = UI.Pill(Sign.Play, "Resume", () => engine.Resume(engine.Ticked)), resumeAll = UI.Pill(Sign.Play, "Resume All", () => engine.Resume(engine.Items));
            Button close = UI.Pill(Sign.Close, "Close", () => ConfirmClose(engine.Ticked, false));
            Button force = UI.Pill(null, "Force Quit", () => ConfirmClose(engine.Ticked, true));
            StackPanel labels = UI.Stack(0, chosen, hint);
            labels.Margin = new Thickness(6, 0, 0, 0);
            Grid bar2 = UI.Columns(new double[] { -1, 0 }, labels, UI.Row(8, resume, resumeAll, pause, close, force));

            SetPage(UI.Stack(0, head, findings, Tiles(use, cpu, gpu, full, disk), middle, card), bar2);

            update = () =>
            {
                MemoryStats m = engine.Memory;
                status.Text = m.StatusText;
                status.Foreground = m.Level == MemoryLevel.Easy ? Look.Quiet : LevelBrush();
                headline.Text = Diagnosis.Headline(engine.Findings);
                dot.Fill = engine.Findings.Any(f => f.Serious) ? Look.Named("Coral") : engine.Findings.Count > 0 ? Look.Named("Amber") : Look.Brand;
                use.Set(Format.Bytes(m.Used), "of " + Format.Bytes(m.Total), m.Pressure);
                cpu.Set(Percent(engine.Processor), Environment.ProcessorCount + " threads", engine.Processor);
                gpu.Set(engine.Graphics == null ? "–" : Percent(engine.Graphics.Value), engine.Graphics == null ? "Not measured here" : "Busiest engine", engine.Graphics ?? 0);
                full.Set(Percent(m.Pressure), m.StatusText, m.Pressure);
                ulong used = engine.DiskTotal - engine.DiskFree;
                disk.Set(Format.Bytes(used), "of " + Format.Bytes(engine.DiskTotal), engine.DiskTotal == 0 ? 0 : (double)used / engine.DiskTotal);
                string now = string.Join("|", engine.Findings.Select(f => f.Title + f.Detail)) + engine.Busy;
                if (now != shown) { shown = now; FillFindings(findings); }
                charts();
                FillList(list);
                List<AppItem> ticked = engine.Ticked;
                chosen.Text = ticked.Count == 0 ? "Nothing selected" : ticked.Count + " selected · " + Format.Bytes(DiskState.Sum(ticked.Select(i => i.Bytes)));
                bool free = engine.Busy == null;
                pause.IsEnabled = free && ticked.Any(i => !engine.IsPaused(i));
                close.IsEnabled = force.IsEnabled = free && ticked.Count > 0;
                bool some = ticked.Any(engine.IsPaused);
                resume.Visibility = some ? Visibility.Visible : Visibility.Collapsed;
                resumeAll.Visibility = !some && engine.AnyPaused ? Visibility.Visible : Visibility.Collapsed;
            };
        }

        private void FillFindings(StackPanel into)
        {
            into.Children.Clear();
            foreach (Finding f in engine.Findings)
            {
                Finding found = f;
                string label = f.Fix == Fix.Close ? "Close" : f.Fix == Fix.Pause ? "Pause" : f.Fix == Fix.Strays ? "Review" : f.Fix == Fix.Disk ? "Make Room" : "Free Memory";
                Button b = UI.Pill(null, label, () => engine.Apply(found, where => Show(where), app => ConfirmClose(new List<AppItem> { app }, false)));
                AutomationProperties.SetName(b, label + ": " + f.Title);
                UI.Id(b, "finding|" + f.Fix + "|" + f.AppId);
                b.IsEnabled = engine.Busy == null;
                b.Margin = new Thickness(12, 0, 0, 0);
                TextBlock icon = UI.Icon(Sign.Info, 17, Look.Named(f.Serious ? "Coral" : "Amber"));
                Border card = UI.Card(UI.Columns(new double[] { 32, -1, 0 }, icon, UI.Stack(1, UI.Text(f.Title, 13.5, null, true), UI.Text(f.Detail, 12, Look.Quiet)), b), 12);
                card.Margin = new Thickness(0, 0, 0, 10);
                into.Children.Add(card);
            }
        }

        private static FrameworkElement AppImage(AppItem i, double size)
        {
            ImageSource source = i.Path == "sample" ? null : AppIcons.For(i.Path);
            if (source != null) return new Image { Source = source, Width = size, Height = size };
            var letter = new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size / 4), Background = Look.NamedFill(new[] { "Sky", "Violet", "Coral", "Mint", "Amber", "Rose" }[i.Name.Sum(c => c) % 6], 0.85) };
            letter.Child = UI.At(UI.Text(i.Name.Substring(0, 1).ToUpperInvariant(), size * 0.5, Brushes.Black, true), HorizontalAlignment.Center);
            return letter;
        }

        private sealed class RunningRow { public FrameworkElement Root; public CheckBox Check; public TextBlock Detail, Cpu, Size; public Meterbar Bar; public Button Pin; }
        private readonly Dictionary<string, RunningRow> rows = new Dictionary<string, RunningRow>(StringComparer.OrdinalIgnoreCase);
        private StackPanel running;
        /// <summary>The order of the rows as drawn, and the one to keep when the screen is drawn anew under the pointer.</summary>
        private string ordered, held;

        private void FillList(StackPanel list)
        {
            IEnumerable<AppItem> wanted = engine.Items.Where(i => (i.Category != Category.System || engine.Settings.On("showSystem")) && i.Name.IndexOf(search, StringComparison.CurrentCultureIgnoreCase) >= 0);
            Func<AppItem, double> key = i => sort == "Processor" ? -i.Cpu : -(double)i.Bytes;
            List<AppItem> items = (sort == "Name" ? wanted.OrderBy(i => i.Category).ThenBy(i => i.Name, StringComparer.CurrentCultureIgnoreCase) : wanted.OrderBy(i => i.Category).ThenBy(key)).ToList();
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
                    string title = group.Key == Category.App ? "Apps" : group.Key == Category.Background ? "Background" : "Windows";
                    string about = group.Key == Category.App ? "With windows" : group.Key == Category.Background ? "No windows, still running" : "Part of Windows, or run by someone else. Shown only";
                    Grid g = UI.Columns(new double[] { -1, 0 }, UI.Row(10, UI.Text(title, 13, null, true), UI.Text(about, 12, Look.Quiet)),
                        UI.Text(group.Count() + " · " + Format.Bytes(DiskState.Sum(group.Select(i => i.Bytes))), 12, Look.Quiet));
                    list.Children.Add(new Border { Child = g, Padding = new Thickness(16, 8, 16, 8), BorderBrush = Look.Line, BorderThickness = new Thickness(0, 1, 0, 0), Background = Look.Solid(Colors.Gray, 0.08) });
                    foreach (AppItem i in group)
                    {
                        RunningRow row;
                        if (!rows.TryGetValue((int)i.Category + i.Id, out row)) rows[(int)i.Category + i.Id] = row = MakeRow(i);
                        list.Children.Add(row.Root);
                    }
                }
                if (items.Count == 0) list.Children.Add(new Border { Child = UI.Text(search.Length > 0 ? "Nothing running has that name" : "Reading…", 13, Look.Quiet), Padding = new Thickness(16) });
                // Taking the rows out took the focus from the one that had it.
                if (within != null && list.IsAncestorOf(within)) within.Focus();
            }
            ulong most = items.Where(i => i.Category != Category.System).Select(i => i.Bytes).DefaultIfEmpty(1UL).Max();
            foreach (AppItem i in items)
            {
                RunningRow r;
                if (!rows.TryGetValue((int)i.Category + i.Id, out r)) continue;
                bool paused = engine.IsPaused(i), can = engine.CanTouch(i);
                r.Check.IsChecked = engine.Selected.Contains(i.Id);
                r.Check.IsEnabled = can;
                r.Detail.Text = (paused ? "Paused · " : i.Suspended ? "Put to sleep by Windows · " : engine.IsKept(i) ? "Kept, never closed or paused · " : "") + Format.Count(i.Members.Count, "process", "processes");
                r.Detail.Foreground = paused ? Look.Named("Amber") : Look.Quiet;
                r.Cpu.Text = i.Cpu < 0.05 ? "" : (i.Cpu / Environment.ProcessorCount).ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + "% CPU";
                r.Size.Text = Format.Bytes(i.Bytes);
                r.Bar.Set((double)i.Bytes / Math.Max(1, most));
            }
        }

        private RunningRow MakeRow(AppItem i)
        {
            string id = i.Id;
            var r = new RunningRow { Detail = UI.Text("", 11.5, Look.Quiet), Cpu = UI.At(UI.Text("", 12, Look.Quiet), HorizontalAlignment.Right), Size = UI.At(UI.Text("", 13, null, true), HorizontalAlignment.Right), Bar = new Meterbar(Look.Brand) { Margin = new Thickness(12, 0, 12, 0) } };
            r.Check = UI.Id(UI.Check(false, i.Name, on => { if (on) engine.Selected.Add(id); else engine.Selected.Remove(id); update(); }), "tick|" + id);
            bool kept = engine.IsKept(i);
            r.Pin = Small(kept ? Sign.Pinned : Sign.Pin, kept ? "Stop keeping " + i.Name : "Never close or pause " + i.Name, () => { AppItem now = engine.Items.FirstOrDefault(x => x.Id == id); if (now != null) engine.ToggleKeep(now); });
            UI.Id(r.Pin, "pin|" + id);
            if (i.Category == Category.System) { r.Pin.Visibility = Visibility.Hidden; r.Check.Visibility = Visibility.Hidden; }
            Grid g = UI.Columns(new double[] { 36, 40, -1, 90, 130, 80, 36 }, r.Check, UI.At(AppImage(i, 26), HorizontalAlignment.Left), UI.Stack(0, UI.Text(i.Name, 13.5, null, true), r.Detail), r.Cpu, r.Bar, r.Size, UI.At(r.Pin, HorizontalAlignment.Right));
            r.Root = new Border { Child = g, Height = 50, Padding = new Thickness(10, 0, 12, 0), BorderBrush = Look.Line, BorderThickness = new Thickness(0, 1, 0, 0) };
            return r;
        }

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

        // MARK: Left running

        private void StrayPage()
        {
            List<Stray> all = engine.StrayList;
            ulong sum = DiskState.Sum(all.Select(s => s.Bytes));
            TextBlock sub;
            string title = engine.StrayCheckFailed ? "Could not check" : !engine.StraysChecked ? "Looking…" : all.Count == 0 ? "Nothing left running" : Format.Bytes(sum) + " still held";
            string about = engine.StrayCheckFailed ? "Windows did not say which programs are in use, so nothing is listed as a leftover."
                : all.Count == 0 ? "Dev servers, MCP servers and coding agents show up here when what started them has closed." : "What started these is closed, but they kept running. Quit the ones you do not need.";
            Grid head = Header(title, about, UI.Pill(Sign.Refresh, "Check Again", engine.CheckStrays), out sub);
            var content = new StackPanel();
            content.Children.Add(head);
            if (all.Count > 0 && !engine.StrayCheckFailed)
            {
                if (!Look.Simple)
                {
                    FrameworkElement map = Map(all.Select(s => new MapTile { Name = s.Title, Bytes = s.Bytes, Id = "map|" + s.Id.Pid + ":" + s.Id.Start, Fill = Look.NamedFill("Violet", Look.OnDark ? 0.55 : 0.75), Ink = Look.Ink, Click = () => Toggle(engine.SelectedStrays, s.Id) }).ToList(), 170);
                    map.Margin = new Thickness(0, 0, 0, 12);
                    content.Children.Add(map);
                }
                var list = new StackPanel();
                foreach (Stray s in all)
                {
                    Stray stray = s;
                    string sign = s.Kind == StrayKind.DevServer ? Sign.Globe : s.Kind == StrayKind.McpServer ? Sign.Net : s.Kind == StrayKind.Agent ? Sign.Robot : Sign.Shell;
                    string detail = s.Name + ", running for " + Format.Ago(DateTime.UtcNow - DateTime.FromFileTimeUtc(s.Id.Start)) + (s.Members.Count > 1 ? ", " + s.Members.Count + " processes" : "");
                    CheckBox check = UI.Id(UI.Check(engine.SelectedStrays.Contains(s.Id), s.Title, on => Toggle(engine.SelectedStrays, stray.Id)), "tick|" + s.Id.Pid + ":" + s.Id.Start);
                    Grid g = UI.Columns(new double[] { 40, 36, -1, 90 }, check, UI.Icon(sign, 17, Look.Named("Violet")), UI.Stack(0, UI.Text(s.Title, 13.5, null, true), UI.Text(detail, 11.5, Look.Quiet)), UI.At(UI.Text(Format.Bytes(s.Bytes), 13, null, true), HorizontalAlignment.Right));
                    g.ToolTip = s.Command + (s.Folder == null ? "" : "\n" + s.Folder);
                    list.Children.Add(new Border { Child = g, Height = 54, Padding = new Thickness(10, 0, 16, 0), BorderBrush = Look.Line, BorderThickness = new Thickness(0, list.Children.Count == 0 ? 0 : 1, 0, 0) });
                }
                content.Children.Add(UI.Card(list, 0));
            }
            int n = all.Count(s => engine.SelectedStrays.Contains(s.Id));
            Button quit = UI.Pill(Sign.Close, engine.Busy ?? (n == 0 ? "Quit" : "Quit " + n), () => Ask("Quit " + Format.Count(n, "leftover", "leftovers") + "?",
                "They end at once, with everything they started. Windows has no gentler way to ask a program without a window, so anything they had not saved is lost.", "Quit", engine.QuitStrays), n > 0);
            quit.IsEnabled = n > 0 && engine.Busy == null;
            Button allButton = UI.Pill(null, n == all.Count ? "Choose None" : "Choose All", () => { if (n == all.Count) engine.SelectedStrays.Clear(); else engine.SelectedStrays.UnionWith(all.Select(s => s.Id)); Show(tab); });
            TextBlock hint = UI.At(UI.Text(n == 0 ? "Click what you want to quit" : Format.Bytes(DiskState.Sum(all.Where(s => engine.SelectedStrays.Contains(s.Id)).Select(s => s.Bytes))) + " selected", 12.5, Look.Quiet), HorizontalAlignment.Right);
            hint.Margin = new Thickness(0, 0, 14, 0);
            SetPage(content, all.Count == 0 || engine.StrayCheckFailed ? null : UI.Columns(new double[] { 0, -1, 0 }, allButton, hint, quit));
        }

        private void Toggle<T>(HashSet<T> set, T id) { if (!set.Remove(id)) set.Add(id); Show(tab); }

        // MARK: Map

        private sealed class MapTile { public string Name, Id; public ulong Bytes; public Brush Fill, Ink; public Action Click; }

        /// <summary>Tiles sized by what they hold. Drawn again when the space for them changes.</summary>
        private static FrameworkElement Map(List<MapTile> tiles, double height)
        {
            var canvas = new Canvas { Height = height, ClipToBounds = true };
            tiles = tiles.Where(t => t.Bytes > 0).OrderByDescending(t => t.Bytes).ToList();
            canvas.SizeChanged += (s, e) =>
            {
                if (!e.WidthChanged) return;
                canvas.Children.Clear();
                Treemap.Tile[] at = Treemap.Layout(tiles.Select(t => (double)t.Bytes).ToList(), e.NewSize.Width, height);
                for (int i = 0; i < tiles.Count; i++)
                {
                    double w = at[i].W - 4, h = at[i].H - 4;
                    if (w < 3 || h < 3) continue;
                    StackPanel words = null;
                    if (w > 52 && h > 46)
                    {
                        TextBlock name = UI.Text(tiles[i].Name, 12, tiles[i].Ink, true);
                        name.TextWrapping = h > 70 ? TextWrapping.Wrap : TextWrapping.NoWrap;
                        name.MaxHeight = 34;
                        words = UI.Stack(1, name, UI.Text(Format.Bytes(tiles[i].Bytes), 11.5, tiles[i].Ink));
                        words.Margin = new Thickness(9, 7, 6, 4);
                        words.Width = Math.Max(0, w - 15);
                    }
                    Button b = UI.Press(words, tiles[i].Name + ", " + Format.Bytes(tiles[i].Bytes), tiles[i].Click, Math.Min(8, Math.Min(w, h) / 3));
                    if (tiles[i].Id != null) UI.Id(b, tiles[i].Id);
                    b.Width = w; b.Height = h;
                    b.Background = tiles[i].Fill;
                    b.HorizontalContentAlignment = HorizontalAlignment.Left;
                    b.ToolTip = tiles[i].Name + ", " + Format.Bytes(tiles[i].Bytes);
                    if (words != null) words.Height = h - 11;
                    Canvas.SetLeft(b, at[i].X + 2);
                    Canvas.SetTop(b, at[i].Y + 2);
                    canvas.Children.Add(b);
                }
            };
            return canvas;
        }

        // MARK: Disk space

        private static readonly string[][] Sections = {
            new[] { "overview", Sign.Grid, "Overview", "Mint" }, new[] { "caches", Sign.Box, "Caches", "Mint" }, new[] { "projects", Sign.Tool, "Projects", "Violet" },
            new[] { "large", Sign.File, "Large Files", "Coral" }, new[] { "models", Sign.Robot, "AI Models", "Amber" }, new[] { "apps", Sign.Apps, "Apps", "Sky" },
        };

        private void DiskPage()
        {
            DiskState d = engine.Disk;
            var tabs = new StackPanel { Orientation = Orientation.Horizontal };
            foreach (string[] s in Sections)
            {
                string id = s[0];
                bool on = section == id;
                Button b = UI.Press(UI.Row(7, UI.Icon(s[1], 13, on ? Look.Paper : Look.Named(s[3])), UI.Text(s[2], 12.5, on ? Look.Paper : Look.Quiet, true)), s[2], () => { section = id; d.Ticked.Clear(); Show("disk"); }, 14);
                b.Height = 28;
                b.Padding = new Thickness(12, 0, 12, 1);
                if (on) b.Background = Look.Ink;
                tabs.Children.Add(b);
            }
            var pills = new Border { Child = tabs, Background = Look.Card, BorderBrush = Look.Faint, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(18), Padding = new Thickness(3), HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 12) };
            var content = new StackPanel();
            content.Children.Add(pills);
            Button scan = d.Scanning ? UI.Pill(Sign.Close, "Stop Scanning", d.Stop) : UI.Pill(Sign.Refresh, d.Scanned ? "Scan Again" : "Scan Everything", d.Scan, !d.Scanned);
            scan.IsEnabled = engine.Busy == null;
            UIElement bar = null;
            TextBlock sub;
            if (section == "overview") { Overview(content, scan, out sub); SetPage(content, null); return; }

            string[] here = Sections.First(s => s[0] == section);
            string[] about = section == "caches" ? new[] { "Kept by apps and tools to save time. Cleaning deletes them, and what made them fetches them again." }
                : section == "projects" ? new[] { "Packages and builds in projects untouched for " + d.IdleDays + " days. They go to the Recycle Bin." }
                : section == "large" ? new[] { "Files over " + d.LargeMegabytes + " MB in Downloads, Desktop, Documents, Music, Pictures and Videos." }
                : section == "models" ? new[] { "What Ollama, Hugging Face and LM Studio downloaded, and what removing each one frees." }
                : new[] { "Uninstall opens the maker's own uninstaller. Sizes are the makers' figures. Store apps are in Windows Settings." };
            StackPanel right = UI.Row(8, scan);
            if (section == "projects")
            {
                right.Children.Insert(0, Choice(new[] { 30, 60, 90, 180 }, " days", d.IdleDays, "idleDays"));
                Button add = UI.Pill(Sign.Folder, "Add Folder", AddFolder);
                add.Margin = new Thickness(8, 0, 0, 0);
                right.Children.Insert(1, add);
                ((FrameworkElement)right.Children[2]).Margin = new Thickness(8, 0, 0, 0);
            }
            if (section == "large") { right.Children.Insert(0, Choice(new[] { 100, 500, 1000 }, " MB", d.LargeMegabytes, "largeMB")); scan.Margin = new Thickness(8, 0, 0, 0); }
            content.Children.Add(Header(here[2], about[0], right, out sub));
            sub.TextWrapping = TextWrapping.Wrap;

            if (!d.Scanned) content.Children.Add(Empty(d.Scanning ? "Scanning…" : "Nothing has been measured yet. A scan only reads, it changes nothing."));
            else if (section == "caches") bar = Caches(content, d);
            else if (section == "apps") AppsList(content, d);
            else bar = Items(content, d, section == "projects" ? d.Projects : section == "large" ? d.Large : d.Models);
            SetPage(content, bar);
        }

        private static Border Empty(string text) { Border b = UI.Card(UI.At(UI.Text(text, 13, Look.Quiet), HorizontalAlignment.Center), 34); return b; }

        private FrameworkElement Choice(int[] values, string unit, int current, string key)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            foreach (int v in values)
            {
                int value = v;
                Button b = UI.Press(UI.Text(v == 1000 && unit == " MB" ? "1 GB" : v + unit, 12, v == current ? Look.Paper : Look.Quiet, true), v + unit, () => { engine.Settings.Set(key, value.ToString()); if (engine.Disk.Scanned) engine.Disk.Scan(); Show(tab); }, 9);
                b.Padding = new Thickness(9, 4, 9, 5);
                if (v == current) b.Background = Look.Ink;
                row.Children.Add(b);
            }
            return row;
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

        private void Overview(StackPanel content, Button scan, out TextBlock sub)
        {
            DiskState d = engine.Disk;
            Button clean = UI.Pill(Sign.Bolt, "Clean Safe Items", () => ConfirmClean(d.Caches.Where(c => c.Caution == null && c.Bytes > 0).ToList()), true);
            clean.IsEnabled = d.SafeBytes > 0 && engine.Busy == null && !d.Scanning;
            content.Children.Add(Header("Disk Space", "What fills your disk, and what can go.", d.Scanned ? UI.Row(8, scan, clean) : UI.Row(8, scan), out sub));
            var used = new Tile(Sign.Disk, "Used", 1);
            var safe = new Tile(Sign.Bolt, "Safe to clean", 2);
            var largest = new Tile(Sign.Layers, "Largest", 0);
            var removed = new Tile(Sign.Bin, "Removed so far", 0);
            content.Children.Add(Tiles(used, safe, largest, removed));
            var groups = new[] {
                new { Section = Sections[4], Bytes = DiskState.Sum(d.Models.Select(i => i.Bytes)), Tiles = d.Models.Select(i => new KeyValuePair<string, ulong>(i.Name, i.Bytes)).ToList() },
                new { Section = Sections[1], Bytes = d.CacheBytes, Tiles = d.Caches.Select(i => new KeyValuePair<string, ulong>(i.Name, i.Bytes)).ToList() },
                new { Section = Sections[3], Bytes = DiskState.Sum(d.Large.Select(i => i.Bytes)), Tiles = d.Large.Select(i => new KeyValuePair<string, ulong>(i.Name, i.Bytes)).ToList() },
                new { Section = Sections[5], Bytes = DiskState.Sum(d.Apps.Select(i => i.Bytes)), Tiles = d.Apps.Select(i => new KeyValuePair<string, ulong>(i.Name, i.Bytes)).ToList() },
                new { Section = Sections[2], Bytes = DiskState.Sum(d.Projects.Select(i => i.Bytes)), Tiles = d.Projects.Select(i => new KeyValuePair<string, ulong>(i.Name, i.Bytes)).ToList() },
            }.Where(g => g.Bytes > 0).OrderByDescending(g => g.Bytes).ToList();

            var segments = new Segments(13);
            var legend = new WrapPanel { Margin = new Thickness(0, 11, 0, 0) };
            Action fill = () =>
            {
                ulong total = engine.DiskTotal, usedBytes = engine.DiskTotal - engine.DiskFree;
                used.Set(Format.Bytes(usedBytes), "of " + Format.Bytes(total) + ", " + Format.Bytes(engine.DiskFree) + " free", total == 0 ? 0 : (double)usedBytes / total);
                safe.Set(d.Scanned ? Format.Bytes(d.SafeBytes) : "–", d.Scanned ? "Comes back when needed" : "Not measured yet", usedBytes == 0 ? 0 : (double)d.SafeBytes / usedBytes);
                largest.Set(groups.Count == 0 ? "–" : Format.Bytes(groups[0].Bytes), groups.Count == 0 ? "Not measured yet" : groups[0].Section[2], groups.Count == 0 || usedBytes == 0 ? 0 : (double)groups[0].Bytes / usedBytes);
                removed.Set(Format.Bytes(d.Removed), "With Boost", 0);
                ulong known = DiskState.Sum(groups.Select(g => g.Bytes)), other = usedBytes > known ? usedBytes - known : 0;
                Color ink = ((SolidColorBrush)Look.Ink).Color;
                var parts = groups.Select(g => new { Name = g.Section[2], g.Bytes, Brush = Look.Named(g.Section[3]) }).ToList();
                parts.Add(new { Name = "Windows and other", Bytes = other, Brush = Look.Solid(ink, 0.32) });
                parts.Add(new { Name = "Free", Bytes = engine.DiskFree, Brush = Look.Solid(ink, 0.12) });
                segments.Set(parts.Select(p => new KeyValuePair<double, Brush>(p.Bytes, p.Brush)));
                legend.Children.Clear();
                foreach (var p in parts)
                {
                    StackPanel one = UI.Row(6, new System.Windows.Shapes.Ellipse { Width = 7, Height = 7, Fill = p.Brush, VerticalAlignment = VerticalAlignment.Center }, UI.Text(p.Name, 12, Look.Quiet), UI.Text(Format.Bytes(p.Bytes), 12, null, true));
                    one.Margin = new Thickness(0, 0, 18, 2);
                    legend.Children.Add(one);
                }
            };
            Border strip = UI.Card(UI.Stack(0, segments, legend), 15);
            legend.Margin = new Thickness(0, 11, 0, 0);
            strip.Margin = new Thickness(0, 0, 0, 12);
            content.Children.Add(strip);
            update = fill;

            if (!d.Scanned) { content.Children.Add(Empty(d.Scanning ? "Scanning caches, projects, large files, AI models and apps…" : "Scan to see what fills it. A scan only reads, it changes nothing.")); return; }
            if (groups.Count == 0) { content.Children.Add(Empty("Nothing worth cleaning was found.")); return; }
            var maps = new WrapPanel();
            foreach (var g in groups)
            {
                string[] s = g.Section;
                Action open = () => { section = s[0]; Show("disk"); };
                UIElement inside;
                List<KeyValuePair<string, ulong>> top = g.Tiles.Where(t => t.Value > 0).OrderByDescending(t => t.Value).ToList();
                if (Look.Simple) inside = UI.Text(Format.Count(top.Count, "item", "items"), 12, Look.Quiet);
                else
                {
                    var tiles = top.Take(9).Select((t, i) => new MapTile { Id = "map|" + s[0] + "|" + i, Name = t.Key, Bytes = t.Value, Fill = Look.NamedFill(s[3], i == 0 ? 0.92 : Look.OnDark ? 0.42 : 0.55), Ink = i == 0 || !Look.OnDark ? Brushes.Black : Look.Ink, Click = open }).ToList();
                    if (top.Count > 9) tiles.Add(new MapTile { Name = top.Count - 9 + " more", Bytes = DiskState.Sum(top.Skip(9).Select(t => t.Value)), Fill = Look.NamedFill(s[3], 0.25), Ink = Look.Ink, Click = open });
                    inside = Map(tiles, 200);
                }
                Button title = UI.Press(UI.Columns(new double[] { 24, -1, 0 }, UI.Icon(s[1], 13, Look.Named(s[3])), UI.Text(s[2], 13, null, true), UI.Text(Format.Bytes(g.Bytes), 13, null, true)), s[2] + ", " + Format.Bytes(g.Bytes), open, 8);
                title.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                title.Padding = new Thickness(5, 4, 5, 5);
                Border card = UI.Card(UI.Stack(6, title, inside), 8);
                card.Margin = new Thickness(0, 0, 10, 10);
                maps.Children.Add(card);
            }
            // Two to a row, the last one alone when they are odd.
            maps.SizeChanged += (o, e) =>
            {
                if (!e.WidthChanged) return;
                for (int i = 0; i < maps.Children.Count; i++) ((FrameworkElement)maps.Children[i]).Width = Math.Max(100, i == maps.Children.Count - 1 && i % 2 == 0 ? e.NewSize.Width - 10 : e.NewSize.Width / 2 - 10.5);
            };
            maps.Margin = new Thickness(0, 0, -10, 0);
            content.Children.Add(maps);
        }

        private Grid Caches(StackPanel content, DiskState d)
        {
            if (d.Caches.Count == 0) { content.Children.Add(Empty("No caches worth cleaning.")); return null; }
            var list = new StackPanel();
            foreach (CleanupTarget t in d.Caches.OrderByDescending(c => c.Bytes))
            {
                CleanupTarget row = t;
                CheckBox check = UI.Check(d.Ticked.Contains(t.Id), t.Name, on => Toggle(d.Ticked, row.Id));
                check.IsEnabled = t.Bytes > 0;
                TextBlock detail = UI.Wrapped(t.Detail, 11.5, Look.Quiet);
                TextBlock care = t.Caution == null ? null : UI.Text(t.Caution, 11.5, Look.Named("Amber"));
                TextBlock held = t.HeldBytes == 0 ? null : UI.Text(Format.Bytes(t.HeldBytes) + " in use by " + t.HeldBy + " stays", 11.5, Look.Named("Sky"));
                list.Children.Add(ListRow(check, UI.Stack(1, UI.Text(t.Name, 13.5, null, true), detail, care, held), null, t.Bytes, list.Children.Count == 0));
            }
            content.Children.Add(UI.Card(list, 0));
            List<CleanupTarget> ticked = d.Caches.Where(c => d.Ticked.Contains(c.Id)).ToList();
            Button safe = UI.Pill(null, "Choose Safe", () => { d.Ticked.Clear(); d.Ticked.UnionWith(d.Caches.Where(c => c.Caution == null && c.Bytes > 0).Select(c => c.Id)); Show(tab); });
            safe.ToolTip = "Only what comes back by itself";
            return ActionBar(safe, DiskState.Sum(ticked.Select(c => c.Bytes)), ticked.Count, UI.Pill(Sign.Bin, engine.Busy ?? "Clean", () => ConfirmClean(ticked), ticked.Count > 0));
        }

        private static Border ListRow(UIElement check, UIElement words, UIElement extra, ulong bytes, bool first)
        {
            Grid g = UI.Columns(new double[] { 40, -1, 0, 86 }, check, words, extra, UI.At(UI.Text(bytes == 0 ? "–" : Format.Bytes(bytes), 13, null, true), HorizontalAlignment.Right));
            return new Border { Child = g, MinHeight = 54, Padding = new Thickness(10, 9, 16, 9), BorderBrush = Look.Line, BorderThickness = new Thickness(0, first ? 0 : 1, 0, 0) };
        }

        private Grid ActionBar(UIElement left, ulong bytes, int count, Button act)
        {
            act.IsEnabled = count > 0 && engine.Busy == null && !engine.Disk.Scanning;
            TextBlock hint = UI.At(UI.Text(count == 0 ? "Nothing selected" : count + " selected · " + Format.Bytes(bytes), 12.5, Look.Quiet), HorizontalAlignment.Right);
            hint.Margin = new Thickness(0, 0, 14, 0);
            return UI.Columns(new double[] { 0, -1, 0 }, left, hint, act);
        }

        private void ConfirmClean(List<CleanupTarget> rows)
        {
            if (rows.Count == 0) return;
            List<string> care = rows.Where(r => r.Caution != null).Select(r => r.Name + ": " + char.ToLowerInvariant(r.Caution[0]) + r.Caution.Substring(1) + ".").ToList();
            Ask("Delete " + Format.Bytes(DiskState.Sum(rows.Select(r => r.Bytes))) + "?",
                string.Join(", ", rows.Select(r => r.Name)) + ". This does not go to the Recycle Bin and cannot be undone. What is in use stays." + (care.Count == 0 ? "" : "\n\n" + string.Join("\n", care)),
                "Delete", () => engine.Disk.Clean(rows));
        }

        private Grid Items(StackPanel content, DiskState d, List<DiskItem> items)
        {
            if (items.Count == 0) { content.Children.Add(Empty(section == "projects" ? "No old project folders found." : section == "large" ? "No files that large." : "No downloaded AI models found.")); return null; }
            var list = new StackPanel();
            foreach (DiskItem i in items)
            {
                DiskItem item = i;
                Button show = Small(Sign.Folder, "Show " + i.Name + " in Explorer", () => { if (!engine.Sample) Process.Start(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"), "/select,\"" + item.Path + "\""); });
                StackPanel words = UI.Stack(1, UI.Text(i.Name, 13.5, null, true), UI.Text(i.Detail, 11.5, Look.Quiet));
                words.ToolTip = i.Path;
                UI.Id(show, "show|" + i.Path);
                list.Children.Add(ListRow(UI.Id(UI.Check(d.Ticked.Contains(i.Path), i.Name, on => Toggle(d.Ticked, item.Path)), "tick|" + i.Path), words, show, i.Bytes, list.Children.Count == 0));
            }
            content.Children.Add(UI.Card(list, 0));
            List<DiskItem> ticked = items.Where(i => d.Ticked.Contains(i.Path)).ToList();
            ulong sum = DiskState.Sum(ticked.Select(i => i.Bytes));
            Button move = UI.Pill(Sign.Bin, engine.Busy ?? "Move to Recycle Bin", () => Ask("Move " + Format.Count(ticked.Count, "item", "items") + " to the Recycle Bin?",
                string.Join(", ", ticked.Take(5).Select(i => i.Name)) + (ticked.Count > 5 ? " and " + (ticked.Count - 5) + " more" : "") + ". That is " + Format.Bytes(sum) + ". You can put it back from there. The space is free once you empty it.", "Move", () => d.Recycle(ticked)), ticked.Count > 0);
            return ActionBar(null, sum, ticked.Count, move);
        }

        private void AppsList(StackPanel content, DiskState d)
        {
            if (d.Apps.Count == 0) { content.Children.Add(Empty("No installed apps found.")); return; }
            var list = new StackPanel();
            foreach (Installed a in d.Apps)
            {
                Installed app = a;
                Button remove = UI.Pill(null, "Uninstall", () => Ask("Uninstall " + app.Name + "?", "This opens " + app.Name + "'s own uninstaller, which takes it from there.", "Open Uninstaller", () => d.Uninstall(app)));
                AutomationProperties.SetName(remove, "Uninstall " + a.Name);
                UI.Id(remove, "uninstall|" + a.Id + "|" + a.Name);
                list.Children.Add(ListRow(UI.At(UI.Icon(Sign.Apps, 16, Look.Named("Sky")), HorizontalAlignment.Center), UI.Stack(1, UI.Text(a.Name, 13.5, null, true), UI.Text(a.Publisher, 11.5, Look.Quiet)), remove, a.Bytes, list.Children.Count == 0));
            }
            content.Children.Add(UI.Card(list, 0));
        }

        // MARK: Settings

        private void SettingsPage()
        {
            TextBlock sub;
            var content = new StackPanel();
            content.Children.Add(Header("Settings", "Boost for Windows " + Program.Version, null, out sub));

            var themes = new WrapPanel();
            foreach (Look.ThemeColors t in Look.Themes)
            {
                Look.ThemeColors theme = t;
                var c = Color.FromRgb((byte)(255 * Math.Min(1, t.Base[0] + t.Light[0] * 0.42)), (byte)(255 * Math.Min(1, t.Base[1] + t.Light[1] * 0.42)), (byte)(255 * Math.Min(1, t.Base[2] + t.Light[2] * 0.42)));
                var swatch = new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), Background = new LinearGradientBrush(c, Color.FromRgb((byte)(255 * t.Base[0]), (byte)(255 * t.Base[1]), (byte)(255 * t.Base[2])), 45) };
                themes.Children.Add(Pick(UI.Row(8, swatch, UI.Text(t.Name, 13, null, true)), t.Name + " theme", Look.Theme == t, () => { Look.Theme = theme; Look.Accent = theme.Accent; engine.Settings.Set("accent", theme.Accent); SetLook("theme", theme.Name); }));
            }
            var accents = new WrapPanel();
            foreach (string a in Look.Accents.Keys)
            {
                string accent = a;
                accents.Children.Add(Pick(new System.Windows.Shapes.Ellipse { Width = 18, Height = 18, Fill = Look.NamedFill(a, 1) }, a + " color, " + (Look.Accent == a ? "chosen" : "not chosen"), Look.Accent == a, () => { Look.Accent = accent; SetLook("accent", accent); }));
            }
            Func<string, bool, Action, UIElement> word = (label, on, act) => Pick(UI.Text(label, 13, null, true), label, on, act);
            content.Children.Add(Group("Look",
                Line("Theme", "Each with its own color", themes), Line("Color", null, accents),
                Line("Brightness", null, UI.Row(0, word("Dark", Look.Dark, () => { Look.Dark = true; SetLook("dark", "1"); }), word("Light", !Look.Dark, () => { Look.Dark = false; SetLook("dark", "0"); }))),
                Line("Material", "Matte is solid, with no silk behind it", UI.Row(0, word("Glass", !Look.Matte, () => { Look.Matte = false; SetLook("matte", "0"); }), word("Matte", Look.Matte, () => { Look.Matte = true; SetLook("matte", "1"); }))),
                Line("View", "Simple leaves out the charts and maps", UI.Row(0, word("Full", !Look.Simple, () => { Look.Simple = false; SetLook("simple", "0"); }), word("Simple", Look.Simple, () => { Look.Simple = true; SetLook("simple", "1"); })))));

            content.Children.Add(Group("General",
                Switch("Start with Windows", "In the background, by the clock", engine.StartsWithWindows, on => engine.StartsWithWindows = on),
                Switch("Tell me when memory stays tight", "After a full minute, with the app using the most. Never closes anything", engine.Settings.On("alerts"), on => engine.Settings.Set("alerts", on)),
                Switch("Show what belongs to Windows", "In the list on the Memory screen. It cannot be closed from there", engine.Settings.On("showSystem"), on => engine.Settings.Set("showSystem", on)),
                Switch("Ctrl+Alt+B opens Boost", "From anywhere", engine.Settings.On("hotkey"), on => { engine.Settings.Set("hotkey", on); HotkeyChanged(); })));

            var kept = new StackPanel();
            foreach (string k in engine.Keep.OrderBy(k => k))
            {
                string id = k;
                Button remove = UI.Id(UI.Pill(null, "Remove", () => engine.ToggleKeep(new AppItem { Id = id })), "kept|" + id);
                AutomationProperties.SetName(remove, "Remove " + Path.GetFileNameWithoutExtension(k) + " from the kept apps");
                kept.Children.Add(Line(Path.GetFileNameWithoutExtension(k), k, remove));
            }
            if (engine.Keep.Count == 0) kept.Children.Add(Line("Nothing yet", "Use the pin beside an app to never close or pause it", null));
            content.Children.Add(Group("Kept apps", kept));

            content.Children.Add(Group("About",
                Line("Copy Report", "Memory figures and app names for a bug report. No paths, no user name", UI.Pill(Sign.Copy, "Copy", CopyReport)),
                Line("Source", "Free and open source, GPL-3.0. This version makes no network connections", UI.Pill(Sign.Globe, "GitHub", () => { if (!engine.Sample) Process.Start("https://github.com/Kernel-Hunter/boost"); })),
                Line("Quit Boost", "Resumes everything it paused", UI.Pill(Sign.Power, "Quit", Program.Quit))));
            SetPage(content, null);
        }

        public Action HotkeyChanged = delegate { };

        public void CopyReport()
        {
            if (engine.Sample) return;
            // Another program can hold the clipboard for a moment.
            try { Clipboard.SetDataObject(engine.Report(), true); engine.Say("Report copied."); }
            catch (System.Runtime.InteropServices.COMException) { engine.Say("The clipboard is in use. Try again."); }
        }

        private static Button Pick(UIElement inside, string name, bool on, Action click)
        {
            Button b = UI.Press(inside, name, click, 10);
            b.Padding = new Thickness(10, 6, 10, 7);
            b.BorderThickness = new Thickness(1.5);
            b.BorderBrush = on ? Look.Brand : Brushes.Transparent;
            b.Margin = new Thickness(0, 0, 4, 0);
            return b;
        }
        private static StackPanel Group(string title, params UIElement[] lines)
        {
            TextBlock head = UI.Text(title, 13, Look.Quiet, true);
            head.Margin = new Thickness(6, 0, 0, 6);
            var s = new StackPanel { Margin = new Thickness(0, 0, 0, 16) };
            s.Children.Add(head);
            var inside = new StackPanel();
            foreach (UIElement l in lines) inside.Children.Add(l);
            s.Children.Add(UI.Card(inside, 6));
            return s;
        }
        private static Grid Line(string title, string about, UIElement control)
        {
            Grid g = UI.Columns(new double[] { -1, 0 }, UI.Stack(0, UI.Text(title, 13.5, null, true), about == null ? null : UI.Text(about, 11.5, Look.Quiet)), control);
            g.Margin = new Thickness(12, 7, 8, 7);
            g.MinHeight = 34;
            return g;
        }
        private static Grid Switch(string title, string about, bool on, Action<bool> changed) { return Line(title, about, UI.Check(on, title, changed)); }
    }

    /// <summary>The icon by the clock, its panel, and the shortcut.</summary>
    public sealed class Tray : IDisposable
    {
        private readonly Engine engine;
        private readonly MainWindow window;
        private readonly Forms.NotifyIcon icon;
        private readonly HwndSource keys;
        private Window panel;
        private DateTime closed;

        public Tray(Engine engine, MainWindow window)
        {
            this.engine = engine;
            this.window = window;
            icon = new Forms.NotifyIcon { Text = "Boost", Icon = OwnIcon(), Visible = true };
            icon.MouseClick += (s, e) => { if (e.Button == Forms.MouseButtons.Left) Toggle(); };
            icon.BalloonTipClicked += (s, e) => window.Open("memory");
            var menu = new Forms.ContextMenuStrip();
            menu.Items.Add("Open Boost", null, (s, e) => window.Bring());
            menu.Items.Add("Free Memory", null, (s, e) => engine.FreeMemory());
            Forms.ToolStripItem resume = menu.Items.Add("Resume everything", null, (s, e) => engine.Resume(engine.Items));
            menu.Items.Add("Quit Boost", null, (s, e) => Program.Quit());
            menu.Opening += (s, e) => resume.Enabled = engine.AnyPaused;
            icon.ContextMenuStrip = menu;
            engine.Alert += Balloon;
            // What happens while the window is closed is said here instead.
            engine.Said += m => { if (m == null) Balloon("Boost is still here", "Click this icon to open it, or right-click to quit."); else if (!window.IsVisible) Balloon("Boost", m); };
            engine.Updated += () =>
            {
                string text = "Boost: memory " + Math.Round(engine.Memory.Pressure * 100) + "% full";
                if (icon.Text != text) icon.Text = text;
            };
            keys = new HwndSource(new HwndSourceParameters("Boost keys") { ParentWindow = new IntPtr(-3) });
            keys.AddHook(Hook);
            window.HotkeyChanged = () => Shortcut(true);
            Shortcut(false);
        }

        /// <summary>Windows refuses to read the icon of a program on a network share.</summary>
        private static System.Drawing.Icon OwnIcon()
        {
            try { return System.Drawing.Icon.ExtractAssociatedIcon(Program.Self); }
            catch (ArgumentException) { return System.Drawing.SystemIcons.Application; }
        }

        private void Balloon(string title, string text) { icon.ShowBalloonTip(6000, title, text, Forms.ToolTipIcon.None); }

        private void Shortcut(bool say)
        {
            Native.UnregisterHotKey(keys.Handle, 1);
            // Ctrl+Alt, and not again while held down. First come, first served, so a refusal is said.
            if (engine.Settings.On("hotkey") && !Native.RegisterHotKey(keys.Handle, 1, 0x4003, 0x42) && say) engine.Say("Ctrl+Alt+B is taken by another app.");
        }

        private IntPtr Hook(IntPtr h, int message, IntPtr w, IntPtr l, ref bool handled) { if (message == 0x312) { window.Bring(); handled = true; } return IntPtr.Zero; }

        private void Toggle()
        {
            // The click that opens it also takes the focus from it and so closes it first.
            if ((DateTime.UtcNow - closed).TotalMilliseconds < 300) return;
            if (panel != null) { panel.Close(); return; }
            engine.Refresh();
            panel = Panel(engine, window);
            Action follow = () => ((Action)panel.Tag)();
            engine.Updated += follow;
            engine.Changed += follow;
            bool closing = false;
            panel.Deactivated += (s, e) => { if (!closing) panel.Close(); };
            panel.Closing += (s, e) => closing = true;
            panel.Closed += (s, e) => { engine.Updated -= follow; engine.Changed -= follow; closed = DateTime.UtcNow; panel = null; };
            Rect area = SystemParameters.WorkArea;
            panel.Loaded += (s, e) => { panel.Left = area.Right - panel.ActualWidth - 4; panel.Top = area.Bottom - panel.ActualHeight - 4; };
            panel.Show();
            panel.Activate();
        }

        /// <summary>Also used to draw the pictures, so it needs no tray to exist.</summary>
        public static Window Panel(Engine engine, MainWindow main)
        {
            var w = new Window { Title = "Boost panel", WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false, Topmost = true, ResizeMode = ResizeMode.NoResize, SizeToContent = SizeToContent.Height, Width = 372, FontFamily = UI.Font, UseLayoutRounding = true };
            var ring = new Donut { Width = 74, Height = 74 };
            TextBlock percent = UI.At(UI.Text("", 16, null, true), HorizontalAlignment.Center), state = UI.Text("", 19, null, true), figures = UI.Text("", 12.5, Look.Quiet);
            var circle = new Grid();
            circle.Children.Add(ring);
            circle.Children.Add(percent);
            StackPanel words = UI.Stack(1, state, figures);
            words.VerticalAlignment = VerticalAlignment.Center;
            words.Margin = new Thickness(14, 0, 0, 0);
            TextBlock why = UI.Wrapped("", 12.5, Look.Named("Amber"));
            var apps = new StackPanel();
            Button free = UI.Pill(Sign.Bolt, "Free Memory", engine.FreeMemory, true);
            free.Height = 42;
            TextBlock disk = UI.Text("", 12, Look.Quiet);
            disk.Margin = new Thickness(10, 0, 0, 0);
            Button open = UI.Pill(null, "Open Boost", () => main.Bring()), copy = UI.Pill(Sign.Copy, null, () => main.CopyReport()), settings = UI.Pill(Sign.Settings, null, () => main.Open("settings")), quit = UI.Pill(Sign.Power, null, Program.Quit);
            AutomationProperties.SetName(copy, "Copy Report");
            AutomationProperties.SetName(settings, "Settings");
            AutomationProperties.SetName(quit, "Quit Boost");
            Border card = UI.Card(UI.Stack(12, UI.Columns(new double[] { 0, -1 }, circle, words), why, free, UI.Text("Using the most memory", 12, Look.Quiet, true), apps, UI.Columns(new double[] { 0, -1, 0 }, open, disk, UI.Row(6, copy, settings, quit))), 16, Look.Solid(((SolidColorBrush)Look.Card).Color));
            card.Margin = new Thickness(8);
            var frame = new Grid();
            frame.Children.Add(card);
            w.Content = frame;
            Action fill = () =>
            {
                MemoryStats m = engine.Memory;
                Brush level = m.Level == MemoryLevel.Easy ? Look.Brand : Look.Named(m.Level == MemoryLevel.Busy ? "Amber" : "Coral");
                ring.Set(new[] { new KeyValuePair<double, Brush>(m.Pressure, level), new KeyValuePair<double, Brush>(1 - m.Pressure, Look.Faint) });
                percent.Text = Math.Round(m.Pressure * 100) + "%";
                state.Text = m.StatusText;
                state.Foreground = m.Level == MemoryLevel.Easy ? Look.Ink : level;
                figures.Text = Format.Bytes(m.Used) + " of " + Format.Bytes(m.Total) + ", " + Format.Bytes(m.PageFileUsed) + " paged";
                why.Text = engine.Findings.Count == 0 ? "" : engine.Findings[0].Title;
                why.Visibility = engine.Findings.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
                free.IsEnabled = engine.Busy == null;
                disk.Text = Format.Bytes(engine.DiskFree) + " free";
                apps.Children.Clear();
                foreach (AppItem i in engine.Items.Where(i => i.Category != Category.System).OrderByDescending(i => i.Bytes).Take(5))
                {
                    ImageSource source = i.Path == "sample" ? null : AppIcons.For(i.Path);
                    Grid line = UI.Columns(new double[] { 32, -1, 0 }, source == null ? (UIElement)UI.Icon(Sign.Apps, 16, Look.Quiet) : new Image { Source = source, Width = 20, Height = 20, HorizontalAlignment = HorizontalAlignment.Left }, UI.Text(i.Name, 13.5, null, true), UI.Text(Format.Bytes(i.Bytes), 13, Look.Quiet));
                    line.Height = 32;
                    apps.Children.Add(line);
                }
            };
            w.Tag = fill;
            fill();
            return w;
        }

        public void Dispose()
        {
            // Or it stays by the clock until the pointer passes over it.
            icon.Visible = false;
            icon.Dispose();
            Native.UnregisterHotKey(keys.Handle, 1);
            keys.Dispose();
        }
    }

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
            Engine e = Sample();
            Func<string, bool> wanted = name => only.Length == 0 || only.Contains(name);
            var w = new MainWindow(e) { WindowStartupLocation = WindowStartupLocation.Manual, Left = -8000, Top = 0, Width = 1180, Height = 800, ShowInTaskbar = false, ShowActivated = false };
            foreach (string name in new[] { "memory", "strays", "disk-overview", "disk-caches", "disk-projects", "disk-large", "disk-models", "disk-apps", "settings" }.Where(wanted))
            {
                string[] at = name.Split('-');
                w.Open(at[0], at.Length > 1 ? at[1] : null);
                Save(w, Path.Combine(folder, name + ".png"));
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
            if (wanted("matte-simple"))
            {
                Look.Theme = Look.Themes[1]; Look.Accent = "Sky"; Look.Dark = Look.Matte = Look.Simple = true;
                w.Build();
                w.Open("memory");
                Save(w, Path.Combine(folder, "matte-simple.png"));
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
            d.Apps = new List<Installed> { new Installed { Name = "Code Editor", Publisher = "Example Software", Bytes = 5400 * MB }, new Installed { Name = "Photo Studio", Publisher = "Example Imaging", Bytes = 3100 * MB }, new Installed { Name = "Team Chat", Publisher = "Example Chat", Bytes = 640 * MB } };
            e.Diagnose();
            return e;
        }
    }
}
