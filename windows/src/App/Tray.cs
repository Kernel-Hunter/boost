using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Boost
{
    /// <summary>The icon by the clock, its panel, and the shortcut.</summary>
    public sealed class Tray : IDisposable
    {
        private readonly Engine engine;
        private readonly MainWindow window;
        private readonly Forms.NotifyIcon icon;
        private readonly HwndSource keys;
        private Window panel;
        private DateTime closed;
        /// <summary>The screen that a click on the last notification opens. Null only brings the window.</summary>
        private string leads;

        public Tray(Engine engine, MainWindow window)
        {
            this.engine = engine;
            this.window = window;
            icon = new Forms.NotifyIcon { Text = "Boost", Icon = OwnIcon(), Visible = true };
            icon.MouseClick += (s, e) => { if (e.Button == Forms.MouseButtons.Left) Toggle(); };
            icon.BalloonTipClicked += (s, e) => { if (leads == null) window.Bring(); else if (leads == "updates") window.Open("settings", "updates"); else window.Open(leads); };
            var menu = new Forms.ContextMenuStrip();
            menu.Items.Add("Open Boost", null, (s, e) => window.Bring());
            menu.Items.Add("Free Memory", null, (s, e) => engine.FreeMemory());
            Forms.ToolStripItem resume = menu.Items.Add("Resume everything", null, (s, e) => engine.Resume(engine.Items));
            menu.Items.Add("Check for Updates…", null, (s, e) => { window.Open("settings", "updates"); engine.Updates.Check(true); });
            menu.Items.Add("Quit Boost", null, (s, e) => Program.Quit());
            menu.Opening += (s, e) => resume.Enabled = engine.AnyPaused;
            icon.ContextMenuStrip = menu;
            engine.Alert += Balloon;
            // What happens while the window is closed is said here instead.
            engine.Said += m => { if (m == null) Balloon("Boost is still here", "Click this icon to open it, or right-click to quit.", null); else if (!window.IsVisible && panel == null) Balloon("Boost", m, null); };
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

        private void Balloon(string title, string text, string where) { leads = where; icon.ShowBalloonTip(6000, title, text, Forms.ToolTipIcon.None); }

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
            Action place = () => { panel.Left = area.Right - panel.ActualWidth - 4; panel.Top = Math.Max(area.Top, area.Bottom - panel.ActualHeight - 4); };
            panel.Loaded += (s, e) => place();
            // It grows and shrinks with what it says, and stands on the taskbar.
            panel.SizeChanged += (s, e) => { if (panel != null) place(); };
            panel.Show();
            panel.Activate();
        }

        /// <summary>Also used to draw the pictures, so it needs no tray to exist.</summary>
        public static Window Panel(Engine engine, MainWindow main)
        {
            var w = new Window { Title = "Boost panel", WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false, Topmost = true, ResizeMode = ResizeMode.NoResize, SizeToContent = SizeToContent.Height, Width = 376, FontFamily = UI.Font, UseLayoutRounding = true };
            var ring = new Ring { Width = 64, Height = 64 };
            TextBlock percent = UI.At(UI.Heavy(UI.Text("", 16)), HorizontalAlignment.Center), state = UI.Text("", 17, null, true), figures = UI.Text("", 12, Look.Quiet);
            var circle = new Grid();
            circle.Children.Add(ring);
            circle.Children.Add(percent);
            StackPanel words = UI.Stack(2, state, figures);
            words.Margin = new Thickness(14, 0, 0, 0);

            var segments = new Segments(8);
            var values = new List<TextBlock>();
            var lines = new[] { new StackPanel { Orientation = Orientation.Horizontal }, new StackPanel { Orientation = Orientation.Horizontal } };
            foreach (var p in MainWindow.Slices(engine.Memory))
            {
                TextBlock v = UI.Medium(UI.Text("", 10));
                StackPanel one = UI.Row(5, new Ellipse { Width = 6, Height = 6, Fill = p.Value.Value, VerticalAlignment = VerticalAlignment.Center }, UI.Text(p.Key, 10, Look.Quiet), v);
                one.Margin = new Thickness(0, 0, 14, 0);
                lines[values.Count / 3].Children.Add(one);
                values.Add(v);
            }
            StackPanel bar = UI.Stack(4, segments, UI.Stack(3, lines));

            var free = new Hero(engine.FreeMemory, 42) { HorizontalAlignment = HorizontalAlignment.Stretch };
            TextBlock said = UI.Wrapped("", 11, Look.Quiet);
            said.TextAlignment = TextAlignment.Center;
            said.Visibility = Visibility.Collapsed;

            var cause = new Glass { Padding = new Thickness(12, 10, 12, 10), Radius = Look.Medium, Lift = 0 };
            var asleep = new Border { Padding = new Thickness(12, 8, 8, 8), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Contrast() != null ? Look.Card : Look.NamedFill("Amber", 0.08) };
            // A version somebody put off stays within reach here.
            var newer = new Border { Padding = new Thickness(12, 8, 8, 8), CornerRadius = new CornerRadius(Look.Medium), Background = Look.Contrast() != null ? Look.Card : Look.Tint(0.06) };
            var apps = new StackPanel();
            StackPanel most = UI.Stack(4, UI.Text("Using the most memory", 11, Look.Quiet, true), apps);

            TextBlock disk = UI.Text("", 11, Look.Quiet);
            disk.Margin = new Thickness(10, 0, 0, 0);
            Func<string, string, Action, Key> small = (sign, name, act) => { Key b = UI.Tip(UI.Pill(sign, null, act, false, 30), name); AutomationProperties.SetName(b, name); b.Width = 42; b.Padding = new Thickness(0, 0, 0, 1); return b; };
            Key copy = small(Sign.Copy, "Copy Report", null);
            copy.Click += (s, e) =>
            {
                main.CopyReport();
                var mark = (Mark)((StackPanel)copy.Content).Children[0];
                mark.Become(Sign.Check);
                var back = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
                back.Tick += (o, a) => { back.Stop(); mark.Become(Sign.Copy); };
                back.Start();
            };
            Grid foot = UI.Columns(new double[] { 0, -1, 0 }, UI.Pill(null, "Open Boost", () => main.Bring()), disk, UI.Row(6, copy, small(Sign.Settings, "Settings", () => main.Open("settings")), small(Sign.Power, "Quit Boost", Program.Quit)));
            StackPanel all = UI.Stack(14, UI.Columns(new double[] { 0, -1 }, circle, words), Look.Simple ? null : bar, free, said, newer, cause, asleep, most, foot);
            var card = new Border { Child = all, Padding = new Thickness(16), Margin = new Thickness(8), CornerRadius = new CornerRadius(Look.Matte ? 12 : 18), BorderBrush = Look.Tint(0.14), BorderThickness = new Thickness(1) };
            card.Background = Look.Matte || Look.Contrast() != null ? Look.Solid(((SolidColorBrush)Look.Card).Color) : (Brush)new ImageBrush(Look.Soft()) { Stretch = Stretch.UniformToFill };
            var frame = new Grid();
            frame.Children.Add(card);
            w.Content = frame;

            string shown = null, listed = null, offered = null;
            Action<string> say = m => { if (string.IsNullOrEmpty(m)) return; said.Text = m; said.Visibility = Visibility.Visible; };
            engine.Said += say;
            w.Closed += (s, e) => engine.Said -= say;
            Action fill = () =>
            {
                MemoryStats m = engine.Memory;
                string level = MainWindow.LevelColor(engine);
                ring.Set(m.Pressure, level);
                percent.Text = Math.Round(m.Pressure * 100) + "%";
                state.Text = m.StatusText;
                state.Foreground = m.Level == MemoryLevel.Easy ? Look.Ink : Look.Named(level);
                figures.Text = Format.Bytes(m.Used) + " of " + Format.Bytes(m.Total) + (m.PageFileUsed == 0 ? "" : ", " + Format.Bytes(m.PageFileUsed) + " paged");
                var slices = MainWindow.Slices(m);
                segments.Set(slices.Select(p => p.Value));
                for (int i = 0; i < values.Count; i++) values[i].Text = Format.Bytes((ulong)slices[i].Value.Key);
                free.Busy = engine.Busy;
                free.IsEnabled = engine.Busy == null;
                disk.Text = Format.Whole(engine.DiskFree) + " free";

                Updates u = engine.Updates;
                bool fetching = u.News == News.Downloading;
                string offer = !u.IsAvailable ? "" : u.Newest + "|" + u.IsReady + "|" + u.Finishing + "|" + u.ByHand + "|" + fetching;
                if (offer != offered)
                {
                    offered = offer;
                    newer.Visibility = offer == "" ? Visibility.Collapsed : Visibility.Visible;
                    if (offer != "")
                    {
                        Key get = UI.Pill(null, u.Finishing ? "Finishing…" : u.IsReady ? "Restart Now" : fetching ? "Downloading…" : u.ByHand ? "Download" : "Update", main.ActOnUpdate, false, 24);
                        get.IsEnabled = !u.Finishing && !fetching;
                        TextBlock what = UI.Medium(UI.Text("Boost " + u.Newest + " is " + (u.IsReady ? "ready" : "available"), 12));
                        what.Margin = new Thickness(9, 0, 9, 0);
                        newer.Child = UI.Columns(new double[] { 0, -1, 0 }, UI.Icon(Sign.Down, 12, Look.Brand, 2.4), what, get);
                    }
                }

                // The likeliest cause, unless the big button already is the cure.
                Finding f = engine.Findings.FirstOrDefault(x => x.Fix != Fix.FreeMemory);
                List<AppItem> still = engine.Items.Where(engine.IsPaused).ToList();
                string now = (f == null ? "" : f.Title + f.Detail) + "|" + still.Count + "|" + engine.Busy;
                if (now != shown)
                {
                    shown = now;
                    cause.Visibility = f == null ? Visibility.Collapsed : Visibility.Visible;
                    if (f != null)
                    {
                        string label = f.Fix == Fix.Close ? "Close" : f.Fix == Fix.Pause ? "Pause" : f.Fix == Fix.Strays ? "Review" : f.Fix == Fix.Disk ? "Make Room" : null;
                        Key mend = label == null ? null : UI.Pill(null, label, () => engine.Apply(f, where => main.Open(where), main.AskToClose), false, 24);
                        if (mend != null) { mend.IsEnabled = engine.Busy == null; mend.Margin = new Thickness(10, 0, 0, 0); AutomationProperties.SetName(mend, label + ": " + f.Title); }
                        cause.Child = UI.Columns(new double[] { -1, 0 }, UI.Stack(1, UI.Medium(UI.Wrapped(f.Title, 12, f.Serious ? Look.Caution : Look.Ink)), UI.Wrapped(f.Detail, 11, Look.Quiet)), mend);
                    }
                    asleep.Visibility = still.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
                    if (still.Count > 0) asleep.Child = UI.Columns(new double[] { -1, 0 }, UI.Medium(UI.Text(still.Count == 1 ? still[0].Name + " is paused" : still.Count + " apps are paused", 12)), UI.Pill(Sign.Play, "Resume All", () => engine.Resume(engine.Items), false, 24));
                }
                List<AppItem> top = engine.Items.Where(i => i.Category != Category.System).OrderByDescending(i => i.Bytes).Take(Look.Simple ? 3 : 5).ToList();
                // Not made anew under the pointer, or a click would meet another app.
                string order = string.Join("|", top.Select(i => i.Id + engine.IsPaused(i) + engine.CanTouch(i)));
                if (order != listed && !(apps.IsMouseOver && apps.Children.Count == top.Count))
                {
                    listed = order;
                    apps.Children.Clear();
                    foreach (AppItem i in top) apps.Children.Add(Row(engine, main, i));
                }
                foreach (FrameworkElement row in apps.Children)
                {
                    AppItem i = engine.Items.FirstOrDefault(x => x.Id == (string)row.Tag);
                    if (i != null) Sizes(row).Text = Format.Bytes(i.Bytes);
                }
            };
            w.Tag = fill;
            fill();
            return w;
        }
        private static TextBlock Sizes(FrameworkElement row) { return ((Grid)((Border)row).Child).Children.OfType<TextBlock>().Last(); }

        /// <summary>One app, with Pause and Close in place of its size while the pointer or the keyboard is on it.</summary>
        private static Border Row(Engine engine, MainWindow main, AppItem item)
        {
            string id = item.Id;
            Func<AppItem> now = () => engine.Items.FirstOrDefault(i => i.Id == id);
            bool paused = engine.IsPaused(item);
            TextBlock name = UI.Text(item.Name, 13), size = UI.At(UI.Text(Format.Bytes(item.Bytes), 12, Look.Quiet), HorizontalAlignment.Right);
            name.Margin = new Thickness(10, 0, 8, 0);
            StackPanel buttons = null;
            if (engine.CanTouch(item))
            {
                Key pause = UI.Dot(paused ? Sign.Play : Sign.Pause, (paused ? "Resume " : "Pause ") + item.Name, () => { AppItem i = now(); if (i == null) return; if (engine.IsPaused(i)) engine.Resume(new[] { i }); else engine.Pause(new[] { i }); }, 26, 11);
                Key close = UI.Dot(Sign.Close, "Close " + item.Name, () => { AppItem i = now(); if (i != null) main.AskToClose(i); }, 26, 11);
                pause.Width = close.Width = 30;
                buttons = UI.At(UI.Row(2, pause, close), HorizontalAlignment.Right);
            }
            Grid g = UI.Columns(new double[] { 0, -1, 0 }, MainWindow.AppImage(item, 24), name, buttons);
            Grid.SetColumn(size, 2);
            g.Children.Add(size);
            var row = new Border { Child = g, Height = 34, Tag = id, Background = Brushes.Transparent, CornerRadius = new CornerRadius(Look.Small), Padding = new Thickness(4, 0, 4, 0), Margin = new Thickness(-4, 0, -4, 0) };
            Action light = () =>
            {
                bool on = buttons != null && (row.IsMouseOver || row.IsKeyboardFocusWithin);
                if (buttons != null) { buttons.Opacity = on ? 1 : 0; buttons.IsHitTestVisible = on; }
                size.Opacity = on ? 0 : 1;
                row.Background = row.IsMouseOver && Look.Contrast() == null ? Look.Tint(0.07) : Brushes.Transparent;
            };
            row.MouseEnter += (s, e) => light();
            row.MouseLeave += (s, e) => light();
            row.IsKeyboardFocusWithinChanged += (s, e) => light();
            light();
            return row;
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
}
