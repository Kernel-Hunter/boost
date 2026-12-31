using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;

namespace Boost
{
    /// <summary>The cloth behind everything. It slides a little when another screen opens.</summary>
    public sealed class Backdrop : FrameworkElement
    {
        private static readonly DependencyProperty SlideProperty = DependencyProperty.Register("Slide", typeof(double), typeof(Backdrop), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        private double to;
        public Backdrop() { ClipToBounds = true; IsHitTestVisible = false; }
        public void Slide(double x, bool glide)
        {
            if (x == to && !glide) return;
            to = x;
            if (glide) UI.Glide(this, SlideProperty, x, 1.4); else { BeginAnimation(SlideProperty, null); SetValue(SlideProperty, x); }
        }
        /// <summary>Where it comes to rest, for the glass that lies over it.</summary>
        public Rect Rest { get { return Fit(ActualWidth, ActualHeight, to); } }
        internal static Rect Fit(double w, double h, double slide)
        {
            double scale = Math.Max((w + 160) / 1000, h / 667);
            return new Rect((w - 1000 * scale) / 2 + slide, (h - 667 * scale) / 2, 1000 * scale, 667 * scale);
        }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            if (w <= 0 || h <= 0) return;
            dc.DrawImage(Look.Silk(), Fit(w, h, (double)GetValue(SlideProperty)));
            Color c = Look.Bright(Look.Accent);
            var glow = new RadialGradientBrush(Look.Fade(c, Look.Dark ? 0.10 : 0.14), Look.Fade(c, 0)) { MappingMode = BrushMappingMode.Absolute, Center = new Point(0, 0), GradientOrigin = new Point(0, 0), RadiusX = 620, RadiusY = 620 };
            dc.DrawRectangle(glow, null, new Rect(0, 0, w, h));
        }
    }

    /// <summary>The window: what stays put, and which screen is in it. The screens are in the files beside this one.</summary>
    public sealed partial class MainWindow : Window
    {
        private readonly Engine engine;
        private readonly Grid root = new Grid { ClipToBounds = true };
        private readonly Border page = new Border();
        private readonly DispatcherTimer toastTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(7) };
        private Border toast;
        private Grid overlay;
        private Backdrop cloth;
        /// <summary>For a report of a freeze.</summary>
        internal string Screen { get { return tab == "disk" ? "disk " + section : tab == "settings" ? "settings " + group : tab; } }
        private string tab = "memory", section = "overview", search = "";
        /// <summary>New figures for the screen that is open, and for the frame around it.</summary>
        private Action update = delegate { }, chrome = delegate { };
        private bool told;

        public MainWindow(Engine engine)
        {
            this.engine = engine;
            Title = "Boost";
            Width = 1180; Height = 800; MinWidth = 1000; MinHeight = 640;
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
            // Glass and the chosen row are placed by where things lie, so after they lie there.
            root.SizeChanged += (s, e) => Dispatcher.BeginInvoke(DispatcherPriority.Loaded, new Action(() => Settle(false)));
            SourceInitialized += (s, e) =>
            {
                int round = 2;      // Windows 11 rounds the corners when asked, and 10 ignores this.
                Native.DwmSetWindowAttribute(new WindowInteropHelper(this).Handle, 33, ref round, 4);
            };
            // Switched on or off while Boost is open. The colours follow a moment later.
            if (!engine.Sample) Microsoft.Win32.SystemEvents.UserPreferenceChanged += (s, e) => Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, new Action(() =>
            {
                if (engine.Settings.Get("dark", "1") != "auto" || Look.Dark == Engine.WindowsIsDark()) return;
                Look.Dark = !Look.Dark;
                Build();
            }));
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

        public void Open(string where, string part = null) { if (part != null) { if (where == "settings") group = part; else section = part; } tab = where; Bring(); }

        /// <summary>Closing the window leaves Boost by the clock, and the first time it says so.</summary>
        protected override void OnClosing(System.ComponentModel.CancelEventArgs e)
        {
            base.OnClosing(e);
            if (engine.Sample || Program.Quitting) return;
            e.Cancel = true;
            Hide();
            // Out of sight it asks of itself what Free Memory asks of others.
            Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, new Action(() => { if (IsVisible) return; GC.Collect(); Native.K32EmptyWorkingSet(Native.GetCurrentProcess()); }));
            if (engine.Settings.On("toldTray") || told) return;
            told = true;
            engine.Settings.Set("toldTray", true);
            engine.Say(null);
        }

        // Frame

        private void SetLook(string key, string value)
        {
            engine.Settings.Set(key, value);
            bool open = bubble != null && bubble.IsOpen;
            Build();
            // The palette stays open while someone tries one colour after the other.
            if (open) OpenLooks();
        }

        public void Build()
        {
            if (bubble != null) bubble.IsOpen = false;
            root.Children.Clear();
            root.RowDefinitions.Clear();
            root.ColumnDefinitions.Clear();
            Background = Look.Solid(Look.Ground);
            root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(200) });
            root.ColumnDefinitions.Add(new ColumnDefinition());
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(56) });
            root.RowDefinitions.Add(new RowDefinition());
            page.IsEnabled = true;
            cloth = null;
            if (!Look.Matte && Look.Contrast() == null)
            {
                cloth = new Backdrop();
                Grid.SetColumnSpan(cloth, 2);
                Grid.SetRowSpan(cloth, 2);
                root.Children.Add(cloth);
            }
            FrameworkElement side = BuildSide(), top = BuildTop();
            Grid.SetRowSpan(side, 2);
            root.Children.Add(side);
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
            update = delegate { };
            bool moved = where != tab;
            tab = where;
            if (moved && search != "") box.Text = "";
            if (tab.StartsWith("pro|", StringComparison.Ordinal) && !ShowsPro) tab = "memory";
            var focused = FocusManager.GetFocusedElement(this) as FrameworkElement;
            string focus = focused == null || !root.IsAncestorOf(focused) ? null : KeyOf(focused);
            int caret = focused is TextBox ? ((TextBox)focused).CaretIndex : 0;
            double at = Scroller == null ? 0 : Scroller.VerticalOffset;
            object same = page.Tag;
            page.Tag = tab + section + Look.Simple;
            bool fresh = !Equals(same, page.Tag);
            chrome();
            switch (tab)
            {
                case "memory": MemoryPage(); break;
                case "strays": StrayPage(); break;
                case "disk": DiskPage(); break;
                case "settings": SettingsPage(); break;
                default: LockedPage(tab.Substring(4)); break;
            }
            update();
            // The same screen again after an action: stay where the person was.
            if (!fresh && Scroller != null) Scroller.ScrollToVerticalOffset(at);
            int order = 0;
            var cards = Scroller == null ? null : Scroller.Content as Panel;
            if (fresh && IsVisible && cards != null) foreach (FrameworkElement card in cards.Children) UI.Arrive(card, order++);
            Settle(moved || fresh);
            if (!string.IsNullOrEmpty(focus) && overlay == null) FocusOn(focus, caret);
        }

        /// <summary>Puts the cloth, the glass and the mark of the chosen row where they belong.</summary>
        private void Settle(bool glide)
        {
            root.UpdateLayout();
            PlacePill(glide);
            if (cloth == null || cloth.ActualWidth <= 0) return;
            int screen = Array.FindIndex(Locked, l => "pro|" + l.Id == tab);
            cloth.Slide(tab == "memory" ? 40 : tab == "strays" ? 10 : tab == "disk" ? -30 : screen < 0 ? 0 : -20 * (screen % 4), glide);
            if (cloth.Rest != Glass.Cloth)
            {
                Glass.Cloth = cloth.Rest;
                foreach (Glass g in Below(root).OfType<Glass>()) g.InvalidateVisual();
            }
            Glass.Settle(root);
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
        /// <summary>The bar lies over the room beside the cards, so nothing moves when it comes.</summary>
        private static readonly ControlTemplate Overlaid = (ControlTemplate)System.Windows.Markup.XamlReader.Parse("<ControlTemplate TargetType='ScrollViewer'" + UI.Ns + "><Grid Background='Transparent'>" +
            "<ScrollContentPresenter x:Name='PART_ScrollContentPresenter' Margin='{TemplateBinding Padding}' CanContentScroll='False'/>" +
            "<ScrollBar x:Name='PART_VerticalScrollBar' HorizontalAlignment='Right' Margin='0,4,4,4' Opacity='0.35' Maximum='{TemplateBinding ScrollableHeight}' ViewportSize='{TemplateBinding ViewportHeight}' Value='{Binding VerticalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}' Visibility='{TemplateBinding ComputedVerticalScrollBarVisibility}'/></Grid><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='PART_VerticalScrollBar' Property='Opacity' Value='1'/></Trigger></ControlTemplate.Triggers></ControlTemplate>");
        private static ScrollViewer Scrolling(UIElement content, Thickness room)
        {
            var v = new ScrollViewer { Content = content, Template = Overlaid, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = room, Focusable = false, PanningMode = PanningMode.VerticalOnly };
            double to = 0;
            DateTime last = DateTime.MinValue;
            v.PreviewMouseWheel += (s, e) =>
            {
                if (v.ScrollableHeight <= 0) return;
                e.Handled = true;
                // The next step counts from where the last one is going. It is not there yet,
                // gliding or not: without a glide it gets there when the window is next drawn.
                bool going = (DateTime.UtcNow - last).TotalSeconds < 0.25;
                last = DateTime.UtcNow;
                to = Math.Max(0, Math.Min(v.ScrollableHeight, (going ? to : v.VerticalOffset) + WheelStep(e.Delta, SystemParameters.WheelScrollLines, v.ViewportHeight)));
                // A wheel turns in notches and wants a glide. A touchpad sends many small steps, which are one already.
                if (Look.Moves && Math.Abs(e.Delta) >= 120) { v.SetValue(OffsetProperty, v.VerticalOffset); UI.Glide(v, OffsetProperty, to, 0.25); }
                else { v.BeginAnimation(OffsetProperty, null); v.ScrollToVerticalOffset(to); }
            };
            // Or the whole window is dragged along at the end of a list.
            v.ManipulationBoundaryFeedback += (s, e) => e.Handled = true;
            return v;
        }
        private static readonly DependencyProperty OffsetProperty = DependencyProperty.RegisterAttached("Offset", typeof(double), typeof(MainWindow), new PropertyMetadata(0.0, (d, e) => ((ScrollViewer)d).ScrollToVerticalOffset((double)e.NewValue)));

        /// <summary>
        /// How far one message of the wheel goes. WPF goes three lines for every message,
        /// however small, so that a touchpad, which sends dozens, would fly to the end.
        /// </summary>
        internal static double WheelStep(int delta, int lines, double page) { return -delta / 120.0 * (lines < 0 ? page * 0.9 : lines * 18.0); }

        /// <summary>A page that scrolls, with a bar of actions that lies over its end and one above that stays.</summary>
        private void SetPage(StackPanel content, UIElement bar, FrameworkElement above = null)
        {
            var g = new Grid();
            g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            g.RowDefinitions.Add(new RowDefinition());
            if (above != null) { above.Margin = new Thickness(18, 10, 18, 4); g.Children.Add(above); }
            // Room at the end, so the last row can be scrolled out from under the bar.
            content.Margin = new Thickness(0, above == null ? 14 : 10, 0, bar == null ? 18 : 92);
            Scroller = Scrolling(content, new Thickness(18, 0, 18, 0));
            Grid.SetRow(Scroller, 1);
            g.Children.Add(Scroller);
            if (bar != null)
            {
                var b = new Glass { Child = bar, Padding = new Thickness(18, 9, 10, 9), Radius = Look.Matte ? 12 : 24, Cover = 0.55, Margin = new Thickness(18, 8, 18, 12), VerticalAlignment = VerticalAlignment.Bottom, MinHeight = 50 };
                Grid.SetRow(b, 1);
                g.Children.Add(b);
            }
            page.Child = g;
        }

        // The side

        private sealed class NavRow { public string Id; public Key Row; public Mark Sign, Lock; public TextBlock Label, Count; public Border Badge; }
        private readonly List<NavRow> navs = new List<NavRow>();
        private Border pill;
        private Grid sideBox;
        private bool ShowsPro { get { return !Look.Simple && engine.Settings.Get("pro", "1") == "1"; } }

        private FrameworkElement BuildSide()
        {
            navs.Clear();
            var nav = new StackPanel();
            var mark = new Image { Source = AppIcons.Mark, Width = 34, Height = 34 };
            RenderOptions.SetBitmapScalingMode(mark, BitmapScalingMode.HighQuality);
            StackPanel logo = UI.Row(9, mark, UI.Heavy(UI.Text("Boost", 17)));
            logo.Margin = new Thickness(12, 16, 0, 18);
            nav.Children.Add(logo);
            nav.Children.Add(Nav("memory", Sign.Memory, "Memory", "Running apps and memory"));
            nav.Children.Add(Nav("strays", Sign.Moon, "Left Running", "Programs that kept going after you closed what started them"));
            nav.Children.Add(Nav("disk", Sign.Disk, "Disk Space", "What fills your disk, and what can go"));
            if (ShowsPro)
            {
                TextBlock pro = UI.Text("Pro", 11, Look.Quiet, true);
                pro.Margin = new Thickness(20, 12, 0, 6);
                nav.Children.Add(pro);
                foreach (LockedScreen l in Locked.Where(l => l.InSide)) nav.Children.Add(Nav("pro|" + l.Id, l.Sign, l.Title, l.Title + ", in Boost Pro", true));
            }

            TextBlock percent = UI.Heavy(UI.Text("", 11));
            var bar = new Meterbar(Look.Brand);
            var memory = new Border { Child = UI.Stack(8, UI.Columns(new double[] { -1, 0 }, UI.Medium(UI.Text("Memory", 10, Look.Quiet)), percent), bar), Padding = new Thickness(12), Margin = new Thickness(10, 8, 10, 10), CornerRadius = new CornerRadius(Look.Matte ? 8 : 12), Background = Look.Contrast() != null ? Look.Card : Look.Tint(0.06) };
            var bottom = new StackPanel();
            var news = new Border { Padding = new Thickness(11, 8, 8, 9), Margin = new Thickness(10, 6, 10, 6), CornerRadius = new CornerRadius(Look.Matte ? 8 : 12), Background = Look.Contrast() != null ? Look.Card : Look.Tint(0.06), Visibility = Visibility.Collapsed };
            string carded = "";
            bottom.Children.Add(news);
            Key settings = Nav("settings", Sign.Settings, "Settings", "Everything you can choose");
            bottom.Children.Add(settings);
            if (!Look.Simple) bottom.Children.Add(memory); else settings.Margin = new Thickness(10, 4, 10, 10);

            sideBox = new Grid();
            sideBox.RowDefinitions.Add(new RowDefinition());
            sideBox.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            pill = new Border { Height = 36, Margin = new Thickness(10, 0, 10, 0), CornerRadius = new CornerRadius(Look.Matte ? 8 : 11), Background = Look.Ink, VerticalAlignment = VerticalAlignment.Top, RenderTransform = new TranslateTransform(), Visibility = Visibility.Hidden };
            Grid.SetRowSpan(pill, 2);
            sideBox.Children.Add(pill);
            ScrollViewer all = Scrolling(nav, new Thickness());
            all.ScrollChanged += (s, e) => { if (e.VerticalChange != 0) PlacePill(false); };
            sideBox.Children.Add(all);
            Grid.SetRow(bottom, 1);
            sideBox.Children.Add(bottom);
            chrome = () =>
            {
                percent.Text = Percent(engine.Memory.Pressure);
                bar.Set(engine.Memory.Pressure, Look.NamedFill(LevelColor(engine), 1));
                foreach (NavRow r in navs)
                {
                    int n = Look.Simple ? 0 : r.Id == "memory" ? engine.Items.Count(i => i.Category == Category.App) : r.Id == "strays" ? engine.StrayList.Count : 0;
                    r.Count.Text = n.ToString();
                    r.Badge.Visibility = n > 0 ? Visibility.Visible : Visibility.Collapsed;
                    bool on = r.Id == tab;
                    Brush ink = on ? Look.Paper : Look.Quiet;
                    r.Label.Foreground = r.Count.Foreground = r.Sign.Foreground = ink;
                    if (r.Lock != null) r.Lock.Foreground = ink;
                    r.Badge.Background = Look.Contrast() != null ? null : on ? Look.PaperTint(0.10) : Look.Tint(0.10);
                    // A high contrast theme has no pill that slides, only the chosen row.
                    r.Row.Background = on && Look.Contrast() != null ? Look.Ink : Brushes.Transparent;
                    AutomationProperties.SetItemStatus(r.Row, on ? "Open" : "");
                }
                Updates u = engine.Updates;
                string tell = u.News == News.None ? "" : u.News + "|" + u.Newest + "|" + u.Finishing + "|" + u.ByHand;
                if (tell != carded) { carded = tell; news.Child = NewsCard(); news.Visibility = tell == "" ? Visibility.Collapsed : Visibility.Visible; }
                crumb.Text = TitleOf(tab);
                find.Visibility = tab == "memory" ? Visibility.Visible : Visibility.Collapsed;
                hero.Busy = engine.Busy;
                hero.IsEnabled = engine.Busy == null;
                maximize.Become(WindowState == WindowState.Maximized ? Sign.Restore : Sign.Maximize);
            };
            return new Glass { Child = sideBox, Radius = Look.Large, Margin = new Thickness(10, 10, 0, 10) };
        }

        private static string TitleOf(string tab)
        {
            LockedScreen l = Locked.FirstOrDefault(x => "pro|" + x.Id == tab);
            return tab == "memory" ? "Memory" : tab == "strays" ? "Left Running" : tab == "disk" ? "Disk Space" : l != null ? l.Title : "Settings";
        }
        internal static string LevelColor(Engine e) { return e.Memory.Level == MemoryLevel.Easy ? Look.Accent : e.Memory.Level == MemoryLevel.Busy ? "Amber" : "Coral"; }
        private static string Percent(double v) { return Math.Round(v * 100) + "%"; }

        private Key Nav(string id, string sign, string label, string help, bool locked = false)
        {
            var r = new NavRow { Id = id, Sign = UI.Icon(sign, 13.5), Label = UI.Text(label, 13, null, true), Count = UI.Figure("", 10.5) };
            r.Count.FontWeight = FontWeights.SemiBold;
            r.Badge = new Border { Child = r.Count, CornerRadius = new CornerRadius(6), Padding = new Thickness(6, 2, 6, 2), VerticalAlignment = VerticalAlignment.Center, Visibility = Visibility.Collapsed };
            if (locked) r.Lock = UI.Icon(Sign.Lock, 9);
            r.Label.Margin = new Thickness(9, 0, 4, 1);
            r.Sign.HorizontalAlignment = HorizontalAlignment.Center;
            r.Row = UI.Press(UI.Columns(new double[] { 18, -1, 0 }, r.Sign, r.Label, locked ? (UIElement)r.Lock : r.Badge), label, () => Show(id), Look.Matte ? 8 : 11);
            r.Row.Height = 36;
            r.Row.Padding = new Thickness(10, 0, 10, 0);
            r.Row.Margin = new Thickness(10, 0, 10, 4);
            r.Row.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            r.Row.ToolTip = help;
            UI.Id(r.Row, "nav|" + id);
            navs.Add(r);
            return r.Row;
        }

        private void PlacePill(bool glide)
        {
            NavRow on = navs.FirstOrDefault(r => r.Id == tab);
            if (pill == null || on == null || on.Row.ActualHeight <= 0 || Look.Contrast() != null || !sideBox.IsAncestorOf(on.Row)) return;
            double y = on.Row.TransformToAncestor(sideBox).Transform(new Point()).Y;
            var move = (TranslateTransform)pill.RenderTransform;
            if (pill.Visibility != Visibility.Visible || !glide || !Look.Moves) { move.BeginAnimation(TranslateTransform.YProperty, null); move.Y = y; }
            else move.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(y, TimeSpan.FromSeconds(0.35)) { EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.25 } });
            pill.Visibility = Visibility.Visible;
        }

        // The top

        private Mark maximize;
        private TextBlock crumb;
        private TextBox box;
        private Glass find;
        private Hero hero;
        private Popup bubble;
        private Key palette;

        private FrameworkElement BuildTop()
        {
            crumb = UI.Text("", 12.5, null, true);
            StackPanel crumbs = UI.Row(8, UI.Text("Boost", 12.5, Look.Quiet), UI.Icon(Sign.Next, 8, Look.Quiet, 2.6), crumb);
            crumbs.IsHitTestVisible = false;
            crumbs.HorizontalAlignment = HorizontalAlignment.Left;

            var look = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            palette = UI.Dot(Sign.Palette, "Theme and colors", OpenLooks);
            if (Look.Simple) look.Children.Add(palette);
            else
            {
                look.Children.Add(UI.Dot(Look.Dark ? Sign.Sun : Sign.MoonFull, Look.Dark ? "Switch to light" : "Switch to dark", () => { Look.Dark = !Look.Dark; SetLook("dark", Look.Dark ? "1" : "0"); }));
                string[] four = { "Mint", "Sky", "Violet", Look.Accent == "Mint" || Look.Accent == "Sky" || Look.Accent == "Violet" ? "Amber" : Look.Accent };
                foreach (string a in four) look.Children.Add(AccentDot(a, "top"));
                look.Children.Add(palette);
                look.Children.Add(UI.Dot(Sign.Bubble, "Report a problem or an idea", OpenFeedback));
                look.Children.Add(UI.Id(UI.Dot(Sign.Settings, "Settings", () => Show("settings")), "top|settings"));
                foreach (FrameworkElement e in look.Children) if (e != look.Children[0]) e.Margin = new Thickness(4, 0, 0, 0);
            }
            Glass pillbox = UI.Capsule(look, 34, new Thickness(Look.Simple ? 4 : 8, 0, Look.Simple ? 4 : 8, 0));

            hero = new Hero(engine.FreeMemory);

            box = new TextBox { Text = search, Background = Brushes.Transparent, BorderThickness = new Thickness(0), Foreground = Look.Ink, CaretBrush = Look.Ink, SelectionBrush = Look.BrandFill, FontSize = 12.5, Width = 110, VerticalAlignment = VerticalAlignment.Center };
            AutomationProperties.SetName(box, "Search apps");
            TextBlock hint = UI.Hint("Search apps");
            hint.Margin = new Thickness(3, 0, 0, 0);
            Key clear = UI.Dot(Sign.CloseRound, "Clear the search", () => { box.Text = ""; box.Focus(); }, 18, 11);
            Action typed = () => { hint.Visibility = search.Length > 0 ? Visibility.Collapsed : Visibility.Visible; clear.Visibility = search.Length > 0 ? Visibility.Visible : Visibility.Collapsed; };
            typed();
            box.TextChanged += (s, e) => { search = box.Text; typed(); ordered = null; update(); };
            var both = new Grid();
            both.Children.Add(hint);
            both.Children.Add(box);
            find = UI.Capsule(UI.Row(8, UI.Icon(Sign.Search, 12, Look.Quiet), both, clear), 34, new Thickness(13, 0, 9, 0));
            WindowChrome.SetIsHitTestVisibleInChrome(find, true);

            maximize = UI.Icon(Sign.Maximize, 9.5, null, 1.7);
            var buttons = new StackPanel { Orientation = Orientation.Horizontal };
            buttons.Children.Add(Caption(UI.Icon(Sign.Minimize, 9.5, null, 1.7), "Minimize", () => WindowState = WindowState.Minimized));
            buttons.Children.Add(Caption(maximize, "Maximize", () => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized));
            buttons.Children.Add(Caption(UI.Icon(Sign.Close, 9.5, null, 1.7), "Close", Close));
            StackPanel right = UI.Row(10, find, pillbox, hero, buttons);
            Grid top = UI.Columns(new double[] { -1, 0 }, Look.Simple ? null : crumbs, right);
            top.Margin = new Thickness(18, 0, 0, 0);
            // Where there is no room for both, what can be pressed comes first.
            top.SizeChanged += (s, e) => crumbs.Visibility = top.ActualWidth - right.ActualWidth < 100 ? Visibility.Hidden : Visibility.Visible;
            return top;
        }

        private Key AccentDot(string accent, string where)
        {
            var dot = new Grid();
            dot.Children.Add(new Ellipse { Width = 11, Height = 11, Fill = Look.NamedFill(accent, 1) });
            if (Look.Accent == accent) dot.Children.Add(new Ellipse { Width = 19, Height = 19, Stroke = Look.Ink, StrokeThickness = 1.5 });
            Key b = UI.Press(dot, accent + " color", () => { Look.Accent = accent; SetLook("accent", accent); }, 11);
            b.Width = b.Height = 22;
            b.ToolTip = accent;
            return UI.Id(b, where + "|" + accent);
        }

        private static Key Caption(UIElement icon, string name, Action click)
        {
            Key b = UI.Press(icon, name, click, 0);
            UI.Id(b, "window|" + name);
            b.Width = 42; b.Height = 56;
            b.Cursor = Cursors.Arrow;
            return b;
        }

        private void OpenLooks()
        {
            root.UpdateLayout();
            Bubble(palette, UI.Stack(8, UI.Text("Material", 11, Look.Quiet, true), MaterialPicker(), UI.Text("Theme", 11, Look.Quiet, true), ThemePicker(), UI.Text("Accent color", 11, Look.Quiet, true), AccentPicker("bubble")), 306);
        }
        /// <summary>A card that hangs from a button until something else is pressed.</summary>
        private void Bubble(FrameworkElement from, UIElement content, double width)
        {
            var card = new Border { Child = content, Width = width, Padding = new Thickness(16), Margin = new Thickness(18), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Card, BorderBrush = Look.Tint(0.14), BorderThickness = new Thickness(1) };
            // The shadow is a card of its own: cast by the one with the words, it would blur them.
            var shade = new Border { Margin = new Thickness(18), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Card, Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 18, ShadowDepth = 5, Direction = 270, Opacity = 0.4 } };
            var both = new Grid();
            both.Children.Add(shade);
            both.Children.Add(card);
            TextElement.SetFontFamily(both, UI.Font);
            bubble = new Popup { Child = both, PlacementTarget = from, Placement = PlacementMode.Bottom, HorizontalOffset = -width / 2, VerticalOffset = -8, StaysOpen = false, AllowsTransparency = true, PopupAnimation = Look.Moves ? PopupAnimation.Fade : PopupAnimation.None };
            bubble.IsOpen = true;
        }

        // Messages

        private void Toast(string message)
        {
            if (string.IsNullOrWhiteSpace(message) || !IsVisible) return;
            HideToast();
            TextBlock words = UI.Medium(UI.Wrapped(message, 12));
            toast = new Glass { Child = words, Padding = new Thickness(16, 9, 16, 10), Radius = Look.Matte ? 8 : 18, Cover = 0.7, MaxWidth = 560, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 76) };
            Grid.SetColumn(toast, 1);
            Grid.SetRow(toast, 1);
            root.Children.Add(toast);
            Settle(false);
            UI.Arrive(toast, 0);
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
            Key no = UI.Pill(null, "Cancel", CloseQuestion);
            // The focus starts on Cancel, so this is how a screen reader comes to read the question.
            AutomationProperties.SetHelpText(no, title + " " + body);
            StackPanel buttons = UI.At(UI.Row(10, no, UI.Pill(null, yes, () => { CloseQuestion(); act(); }, true)), HorizontalAlignment.Right);
            Over(UI.Stack(14, UI.Heavy(UI.Wrapped(title, 17)), UI.Wrapped(body, 13, Look.Quiet), buttons), 440, no);
        }
        /// <summary>Lays a card over the window. What lies behind cannot be reached, by the pointer, the keys or a screen reader.</summary>
        private void Over(UIElement content, double width, Control first)
        {
            CloseQuestion();
            var from = FocusManager.GetFocusedElement(this) as FrameworkElement;
            asker = from == null ? null : KeyOf(from);
            var card = new Glass { Child = content, Padding = new Thickness(22), Radius = Look.Large, Cover = 0.8, Width = width, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
            overlay = new Grid { Background = Look.Solid(Colors.Black, 0.55) };
            overlay.Children.Add(card);
            KeyboardNavigation.SetTabNavigation(overlay, KeyboardNavigationMode.Cycle);
            Grid.SetColumnSpan(overlay, 2);
            Grid.SetRowSpan(overlay, 2);
            foreach (UIElement behind in root.Children) if (behind != toast) behind.IsEnabled = false;
            root.Children.Add(overlay);
            Settle(false);
            UI.Arrive(card, 0);
            if (first != null) first.Focus();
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
            if (e.Key == System.Windows.Input.Key.Escape && overlay != null) { CloseQuestion(); e.Handled = true; }
            if (e.Key == System.Windows.Input.Key.F5) { engine.Refresh(); engine.CheckStrays(); }
            base.OnPreviewKeyDown(e);
        }

        /// <summary>The title of a screen, with one line under it.</summary>
        private static Grid Header(string title, string sub, UIElement right, out TextBlock subtitle)
        {
            subtitle = UI.Text(sub, 13, Look.Quiet);
            Grid g = UI.Columns(new double[] { -1, 0 }, UI.Stack(0, UI.Heavy(UI.Text(title, 30)), subtitle), right);
            g.Margin = new Thickness(4, 0, 4, 0);
            return g;
        }

        /// <summary>One of a few, side by side in a capsule. The chosen one is the only one filled.</summary>
        internal static Border Segmented(string about, string[] names, int chosen, Action<int> pick, double width = 0, bool wide = false)
        {
            var g = new UniformGrid { Rows = 1 };
            for (int i = 0; i < names.Length; i++)
            {
                int at = i;
                bool on = i == chosen;
                Key b = UI.Press(UI.Text(names[i], 11, on ? Look.Paper : Look.Quiet, true), about + ": " + names[i], () => pick(at), Look.Matte ? 5 : 7, on ? Face.Ink : Face.Ghost);
                b.Height = 22;
                if (width > 0) b.Width = width;
                b.Padding = new Thickness(width > 0 || wide ? 0 : 12, 0, width > 0 || wide ? 0 : 12, 1);
                AutomationProperties.SetItemStatus(b, on ? "Chosen" : "");
                g.Children.Add(b);
            }
            return new Border { Child = g, Padding = new Thickness(2), CornerRadius = new CornerRadius(Look.Matte ? 7 : 9), Background = Look.Contrast() != null ? Look.Card : Look.Tint(0.08), HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        }
    }
}
