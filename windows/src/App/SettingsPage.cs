using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;

namespace Boost
{
    /// <summary>Settings: a list at the left, one page at the right. And the sheet for a word to the maker.</summary>
    public sealed partial class MainWindow
    {
        private string group = "general";
        internal static readonly string[][] SettingGroups = {
            new[] { "general", Sign.Settings, "General" }, new[] { "look", Sign.Palette, "Look" }, new[] { "free", Sign.Bolt, "Free Memory" }, new[] { "cleaning", Sign.Disk, "Disk Cleaning" },
            new[] { "alerts", Sign.Alert, "Alerts" }, new[] { "kept", Sign.Pin, "Kept Apps" }, new[] { "about", Sign.Info, "About" }, new[] { "updates", Sign.Update, "Updates" },
        };

        private void SettingsPage()
        {
            var list = new StackPanel();
            foreach (string[] s in SettingGroups)
            {
                string id = s[0];
                bool on = group == id;
                TextBlock name = UI.Text(s[2], 13, null, on);
                name.Margin = new Thickness(8, 0, 0, 1);
                bool forced = Look.Contrast() != null;
                Mark sign = UI.Icon(s[1], 12.5, on && forced ? Look.Paper : on ? Look.Brand : Look.Quiet);
                sign.HorizontalAlignment = HorizontalAlignment.Center;
                if (on && forced) name.Foreground = Look.Paper;
                Key row = UI.Press(UI.Columns(new double[] { 20, -1 }, sign, name), s[2], () => { if (group == id) return; group = id; page.Tag = null; Show("settings"); }, Look.Small);
                row.Height = 34;
                row.Padding = new Thickness(10, 0, 10, 0);
                row.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                row.Background = !on ? Brushes.Transparent : forced ? Look.Ink : Look.NamedFill(Look.Accent, 0.16);
                AutomationProperties.SetItemStatus(row, on ? "Open" : "");
                list.Children.Add(UI.Id(row, "group|" + id));
            }
            var side = new Grid();
            side.RowDefinitions.Add(new RowDefinition());
            side.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            side.Children.Add(list);
            TextBlock version = UI.Text("Boost " + Program.Version, 11, Look.Quiet);
            version.Margin = new Thickness(10, 8, 0, 2);
            Grid.SetRow(version, 1);
            side.Children.Add(version);

            string[] here = SettingGroups.First(s => s[0] == group);
            var lines = new List<UIElement> { UI.Text(here[2], 17, null, true) };
            lines.AddRange(group == "look" ? LookLines() : group == "free" ? FreeLines() : group == "cleaning" ? CleaningLines() : group == "alerts" ? AlertLines() : group == "kept" ? KeptLines() : group == "about" ? AboutLines() : group == "updates" ? UpdateLines() : GeneralLines());
            Glass card = UI.Card(UI.Stack(16, lines.ToArray()), 22);
            var content = new StackPanel { Margin = new Thickness(0, 14, 0, 18) };
            content.Children.Add(card);
            Scroller = Scrolling(content, new Thickness(0, 0, 18, 0));
            Grid g = UI.Columns(new double[] { 226, -1 }, new Glass { Child = side, Padding = new Thickness(12), Radius = Look.Large, Margin = new Thickness(18, 14, 12, 18) }, Scroller);
            page.Child = g;
        }

        private UIElement[] GeneralLines()
        {
            return new UIElement[] {
                Switch("Start with Windows", "In the background, by the clock.", engine.StartsWithWindows, on => engine.StartsWithWindows = on),
                Switch("Open Boost with Ctrl+Alt+B", "From anywhere.", engine.Settings.On("hotkey"), on => { engine.Settings.Set("hotkey", on); HotkeyChanged(); }),
                Switch("Show what belongs to Windows", "In the list on the Memory screen. It cannot be closed from there.", engine.Settings.On("showSystem"), on => engine.Settings.Set("showSystem", on)),
                Switch("Show what Boost Pro adds", "Its screens appear in the sidebar with a lock.", engine.Settings.Get("pro", "1") == "1", on => { engine.Settings.Set("pro", on); Build(); }),
                Switch("Report faults by itself", "After a crash, a freeze or a figure that cannot be true, sends what broke, the version, your Windows version, and how much memory and how many processors this PC has. Never your name, files or apps.", engine.Reporting, on => engine.Reporting = on),
                UI.Rule(),
                Line("Quit Boost", "Closing the window keeps it by the clock. Quitting resumes everything it paused.", UI.Pill(Sign.Power, "Quit", Program.Quit)),
            };
        }

        private UIElement[] LookLines()
        {
            string dark = engine.Settings.Get("dark", "1");
            string[] kinds = { "1", "0", "auto" };
            return new UIElement[] {
                Line("Appearance", null, Segmented("Appearance", new[] { "Dark", "Light", "Same as Windows" }, Math.Max(0, Array.IndexOf(kinds, dark)), i => { Look.Dark = kinds[i] == "auto" ? Engine.WindowsIsDark() : kinds[i] == "1"; SetLook("dark", kinds[i]); })),
                Line("View", "Simple shows one figure and your apps, and leaves out the charts, counts and extra buttons. Everything still works.", Segmented("View", new[] { "Full", "Simple" }, Look.Simple ? 1 : 0, i => { Look.Simple = i == 1; SetLook("simple", i == 1 ? "1" : "0"); })),
                Line("Material", "Matte has solid surfaces and quieter colors, with no glass and no glow. The screens stay the same.", MaterialPicker(170)),
                UI.Rule(),
                UI.Stack(10, UI.Medium(UI.Text("Theme", 13)), ThemePicker()),
                UI.Stack(8, UI.Medium(UI.Text("Accent color", 13)), AccentPicker("settings")),
            };
        }

        private UIElement[] FreeLines()
        {
            return new UIElement[] {
                Switch("Also clear Windows' own caches", "Asks for administrator rights each time. The file cache shrinks and identical memory is kept once. Files open slower for a while, so it is rarely worth it.", engine.Settings.On("deep"), on => engine.Settings.Set("deep", on)),
                Switch("Also empty the memory cache", "Clears what Windows keeps in RAM to open things faster, shown as Cached. Asks for administrator rights each time. Windows gives this memory to apps anyway, so expect a slower minute, not a faster PC.", engine.Settings.On("ramCache"), on => engine.Settings.Set("ramCache", on)),
                UI.Rule(),
                UI.Wrapped("Free Memory never closes your apps and never deletes a file. It leaves the app in front, anything busy or paused, what you keep and Windows itself alone, and stops as soon as the page file starts to grow.", 12, Look.Quiet),
            };
        }

        private UIElement[] CleaningLines()
        {
            DiskState d = engine.Disk;
            var all = new List<UIElement> {
                Line("Old builds", "Build folders in projects nobody touched for this long.", Rule("Untouched for", new[] { 30, 60, 90, 180 }, v => v + " days", d.IdleDays, "idleDays")),
                Line("Large files", "Files in your own folders from this size on.", Rule("At least", new[] { 50, 100, 500, 1000 }, v => v == 1000 ? "1 GB" : v + " MB", d.LargeMegabytes, "largeMB")),
                Line("Project folders", "Boost looks in the usual places. Add the ones it does not know.", UI.Pill(Sign.FolderPlus, "Add Folder", AddFolder)),
            };
            foreach (string r in d.ExtraRoots)
            {
                string root = r;
                all.Add(Line(Path.GetFileName(r), r, Named(UI.Pill(null, "Remove", () => { d.DropRoot(root); Show(tab); }, false, 24), "Stop looking in " + r)));
            }
            d.ReadDrives();
            if (d.Drives.Count > 1)
            {
                all.Add(UI.Rule());
                all.Add(Line("Disks", "Where Boost looks for large files and old builds. Windows, programs and games are left out.", null));
                all.AddRange(DriveLines());
            }
            Key clear = UI.Pill(null, "Clear", () => { d.Forget(); Show(tab); });
            clear.IsEnabled = d.Removed > 0 || d.Log.Count > 0;
            all.Add(UI.Rule());
            all.Add(Line("History", d.Removed == 0 ? "Nothing removed so far. Kept on this PC only." : Format.Bytes(d.Removed) + " removed so far. Kept on this PC only.", Named(clear, "Clear the history")));
            return all.ToArray();
        }

        private UIElement[] AlertLines()
        {
            return new UIElement[] {
                Switch("When memory stays tight", "After a minute of it, with the app using the most. Short spikes are ignored.", engine.Settings.On("alerts"), on => engine.Settings.Set("alerts", on)),
                Switch("When the page file climbs", "Windows moves memory to the disk when it runs short, and everything gets slower.", engine.Settings.On("pageAlerts"), on => { engine.Settings.Set("pageAlerts", on); Show(tab); }),
                !engine.Settings.On("pageAlerts") ? null : Line("Above", null, Segmented("Above", new[] { "1 GB", "2 GB", "4 GB" }, Math.Max(0, Array.IndexOf(new[] { 1, 2, 4 }, engine.Settings.Number("pageGB", 2))), i => { engine.Settings.Set("pageGB", new[] { "1", "2", "4" }[i]); Show(tab); })),
                UI.Rule(),
                UI.Wrapped("Boost only tells you. It never closes or pauses anything by itself.", 12, Look.Quiet),
            }.Where(l => l != null).ToArray();
        }

        private UIElement[] KeptLines()
        {
            var all = new List<UIElement> { UI.Wrapped("Boost never closes, pauses or trims these. Use the pin beside an app on the Memory screen to add one.", 12, Look.Quiet) };
            foreach (string k in engine.Keep.OrderBy(k => k))
            {
                string id = k;
                Key remove = Named(UI.Pill(null, "Remove", () => engine.ToggleKeep(new AppItem { Id = id }), false, 24), "Remove " + Path.GetFileNameWithoutExtension(k) + " from the kept apps");
                all.Add(Line(Path.GetFileNameWithoutExtension(k), k, UI.Id(remove, "kept|" + id)));
            }
            if (engine.Keep.Count == 0) all.Add(Nothing(Sign.Pin, "Nothing kept yet", "Pin the apps that must never be touched, whatever you tick."));
            return all.ToArray();
        }

        private UIElement[] AboutLines()
        {
            return new UIElement[] {
                Line("Version", Program.Version + ". It connects only to look for updates and to report a fault, and you can turn off both.", null),
                Line("Source", "Free and open source, GPL-3.0.", UI.Pill(Sign.Globe, "GitHub", () => Browse(Home))),
                UI.Rule(),
                Line("Report a problem or an idea", "Opens GitHub in your browser, filled in.", UI.Pill(Sign.Bubble, "Tell Us", OpenFeedback)),
                Line("Copy Report", "Memory figures and app names. No paths, no user name.", UI.Pill(Sign.Copy, "Copy", CopyReport)),
            };
        }

        private UIElement[] UpdateLines()
        {
            Updates u = engine.Updates;
            Grid installs = Switch("Install updates by itself", "Installs new versions while you are not using Boost. It restarts by the clock.", u.Installs, on => { u.Installs = on; Show(tab); });
            installs.IsEnabled = u.Looks;
            installs.Opacity = u.Looks ? 1 : 0.5;
            TextBlock status = UI.Wrapped("", 13, Look.Quiet);
            status.Margin = new Thickness(0, 0, 24, 0);
            status.VerticalAlignment = VerticalAlignment.Center;
            bool act = u.IsReady || (u.IsAvailable && u.News != News.Downloading);
            Key press = act ? UI.Pill(null, ActionOnUpdate(u.IsReady ? "Restart and Update" : "Update"), ActOnUpdate, true) : UI.Pill(null, "Check Now", () => u.Check(true));
            press.IsEnabled = act ? !u.Finishing : !u.Checking && u.News != News.Downloading;
            update = () => status.Text = u.Status(DateTime.UtcNow);
            return new UIElement[] {
                Switch("Check for updates", "When Boost opens and every five minutes.", u.Looks, on => { u.Looks = on; Show(tab); }),
                installs,
                UI.Rule(),
                UI.Columns(new double[] { -1, 0 }, status, UI.Id(press, "update")),
                Line("What is new", "The list of changes, on GitHub.", UI.Pill(Sign.Globe, "Open", () => Browse(u.Notes))),
                UI.Rule(),
                UI.Wrapped("Boost asks for one small file and sends nothing about you or this PC. A new version is only installed when it carries the signature of Boost's maker.", 12, Look.Quiet),
            };
        }
        private string ActionOnUpdate(string otherwise) { return engine.Updates.Finishing ? "Finishing…" : engine.Updates.ByHand && !engine.Updates.IsReady ? "Download" : otherwise; }
        internal void ActOnUpdate()
        {
            Updates u = engine.Updates;
            if (u.IsReady) u.RestartNow(); else if (u.ByHand) Browse(u.Notes); else u.Fetch(true);
        }

        /// <summary>What there is to say about an update, at the foot of the side on every screen, where it covers nothing.</summary>
        private UIElement NewsCard()
        {
            Updates u = engine.Updates;
            if (u.News == News.None) return null;
            bool act = u.News == News.Ready || u.News == News.Available;
            Mark sign = UI.Icon(u.News == News.Updated ? Sign.Check : Sign.Down, 11, Look.Brand, 2.4);
            TextBlock words = UI.Text(u.News == News.Downloading ? "Downloading " + u.Newest : u.News == News.Updated ? "Updated to " + u.Newest : u.Newest + (u.News == News.Ready ? " is ready" : " is available"), 12, null, true);
            words.Margin = new Thickness(7, 0, 2, 0);
            Key shut = u.News == News.Downloading ? null : UI.Id(UI.Dot(Sign.Close, act ? "Later" : "Close this message", u.Later, 20, 8), "news|later");
            Key go = !act ? null : UI.Id(UI.Pill(null, ActionOnUpdate(u.IsReady ? "Restart Now" : "Update"), ActOnUpdate, true, 28), "news|go");
            if (go != null)
            {
                go.HorizontalAlignment = HorizontalAlignment.Stretch;
                go.IsEnabled = !u.Finishing;
                go.ToolTip = u.Finishing ? "Restarts as soon as Boost has finished what it is doing." : u.IsReady ? "Restart Boost to use it. It takes a few seconds." : null;
            }
            return UI.Stack(8, UI.Columns(new double[] { 0, -1, 0 }, sign, words, shut), go);
        }

        private static Key Named(Key b, string name) { AutomationProperties.SetName(b, name); return b; }
        private static Grid Line(string title, string about, UIElement control)
        {
            StackPanel words = UI.Stack(2, UI.Medium(UI.Text(title, 13)), about == null ? null : UI.Wrapped(about, 11.5, Look.Quiet));
            words.Margin = new Thickness(0, 0, 24, 0);
            return UI.Columns(new double[] { -1, 0 }, words, control);
        }
        private static Grid Switch(string title, string about, bool on, Action<bool> changed) { return Line(title, about, UI.Check(on, title, changed, TickKind.Switch)); }

        // The look, here and in the pop-up at the top

        private FrameworkElement MaterialPicker(double width = 0)
        {
            Border b = Segmented("Material", new[] { "Glass", "Matte" }, Look.Matte ? 1 : 0, i => { Look.Matte = i == 1; SetLook("matte", i == 1 ? "1" : "0"); }, 0, true);
            if (width > 0) b.Width = width;
            return b;
        }

        private FrameworkElement ThemePicker()
        {
            var all = new WrapPanel { MaxWidth = 290, HorizontalAlignment = HorizontalAlignment.Left };
            foreach (Look.ThemeColors t in Look.Themes)
            {
                Look.ThemeColors theme = t;
                bool on = Look.Theme == t;
                var picture = new Border { Width = 84, Height = 48, CornerRadius = new CornerRadius(Look.Small), Background = Look.Swatch(t), BorderBrush = Look.Tint(on ? 0.95 : 0.16), BorderThickness = new Thickness(on ? 2 : 1) };
                picture.Child = new Border { Width = 26, Height = 5, CornerRadius = new CornerRadius(2.5), Background = Look.NamedFill(t.Accent, 1), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(on ? 7 : 8) };
                Key b = UI.Press(UI.Stack(4, picture, UI.At(UI.Text(t.Name, 11, on ? Look.Ink : Look.Quiet, on), HorizontalAlignment.Center)), t.Name + " theme", () =>
                {
                    Look.Theme = theme;
                    Look.Accent = theme.Accent;
                    engine.Settings.Set("accent", theme.Accent);
                    SetLook("theme", theme.Name);
                }, Look.Small);
                b.Width = 90;
                b.Padding = new Thickness(3, 3, 3, 4);
                b.Margin = new Thickness(0, 0, 4, 4);
                AutomationProperties.SetItemStatus(b, on ? "Chosen" : "");
                all.Children.Add(b);
            }
            return all;
        }

        private FrameworkElement AccentPicker(string where)
        {
            var all = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Left };
            foreach (string a in Look.Accents.Keys)
            {
                Key b = AccentDot(a, where);
                b.Margin = new Thickness(0, 0, 8, 0);
                AutomationProperties.SetItemStatus(b, Look.Accent == a ? "Chosen" : "");
                all.Children.Add(b);
            }
            return all;
        }

        // What leaves this window

        public Action HotkeyChanged = delegate { };
        internal const string Home = "https://github.com/Kernel-Hunter/boost";

        /// <summary>Hands an address to the browser. Boost itself connects only to look for updates.</summary>
        private void Browse(string address)
        {
            if (engine.Sample) return;
            try { using (Process.Start(new ProcessStartInfo(address) { UseShellExecute = true })) { } }
            catch (System.ComponentModel.Win32Exception) { engine.Say("No browser was opened. The address is " + Home); }
        }

        public void CopyReport()
        {
            if (engine.Sample) return;
            // Another program can hold the clipboard for a moment.
            try { Clipboard.SetDataObject(engine.Report(), true); engine.Say("Report copied."); }
            catch (System.Runtime.InteropServices.COMException) { engine.Say("The clipboard is in use. Try again."); }
        }

        private static readonly string[] Kinds = { "Problem", "Idea", "I like it" }, Asked = { "What happened, and what did you expect?", "What should Boost do?", "What works well for you?" };
        private static readonly string[] Abouts = { "Everything", "The new look", "Memory", "Left Running", "Disk Space", "Panel by the clock", "Settings", "Boost Pro screens" };
        private int kind, about;
        private string note = "";
        private bool details = true;

        /// <summary>The address of a new issue with everything filled in. Browsers and GitHub refuse one that is much longer.</summary>
        internal static string IssueAddress(string kind, string about, string words, string details)
        {
            words = Cut(words.Trim(), 8000);
            string first = words.Split('\n')[0].Trim();
            if (first.Length > 60) first = Cut(first, 60).TrimEnd() + "…";
            string title = "[" + kind + "] " + (about == Abouts[0] ? "" : about + ": ") + first;
            Func<string, string> body = w => "**" + kind + "**, about: " + about + "\n\n" + w + (details == null ? "" : "\n\n" + details);
            Func<string, string> address = w => Home + "/issues/new?title=" + Uri.EscapeDataString(title) + "&body=" + Uri.EscapeDataString(body(w));
            string shown = words;
            // Cut by what it takes once escaped: in most scripts a letter takes nine signs there.
            while (address(shown).Length > 7500 && shown.Length > 0) shown = Cut(shown, Math.Max(0, shown.Length - 200));
            return address(shown.Length < words.Length ? shown + "…" : shown);
        }
        /// <summary>Never through the middle of a pair of signs that make one letter: half of one cannot be escaped at all.</summary>
        private static string Cut(string s, int to) { return s.Length <= to ? s : s.Substring(0, to > 0 && char.IsHighSurrogate(s[to - 1]) ? to - 1 : to); }

        private void OpenFeedback()
        {
            Key send = UI.Pill(Sign.Next, "Continue on GitHub", null, true, 34);
            var box = new TextBox { Text = note, AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, Height = 120, FontSize = 13, Padding = new Thickness(8), Foreground = Look.Ink, CaretBrush = Look.Ink, SelectionBrush = Look.BrandFill, Background = Look.Contrast() != null ? Look.Card : Look.Tint(0.06), BorderBrush = Look.Tint(0.14), VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            AutomationProperties.SetName(box, Asked[kind]);
            Action refresh = () => send.IsEnabled = note.Trim().Length > 0;
            box.TextChanged += (s, e) => { note = box.Text; refresh(); };
            refresh();
            string facts = engine.Details();
            TextBlock seen = UI.Wrapped(facts, 11, Look.Quiet);
            seen.Visibility = Visibility.Collapsed;
            Key show = null;
            show = UI.Pill(null, "Show", () => { bool open = seen.Visibility != Visibility.Visible; seen.Visibility = open ? Visibility.Visible : Visibility.Collapsed; UI.Say(show, open ? "Hide" : "Show"); }, false, 24);
            Tick add = UI.Check(details, "Add details about this PC", on => details = on);
            TextBlock what = UI.Text("Add details about this PC", 12);
            what.Margin = new Thickness(8, 0, 8, 0);
            StackPanel all = UI.Stack(12, UI.Columns(new double[] { -1, 0 }, UI.Heavy(UI.Text("Tell us", 17)), UI.Dot(Sign.Close, "Close this", CloseQuestion, 26, 10)),
                UI.Columns(new double[] { -1, 0 }, Segmented("Kind", Kinds, kind, i => { kind = i; OpenFeedback(); }), Choice("About", Enumerable.Range(0, Abouts.Length).ToArray(), v => Abouts[v], about, v => { about = v; OpenFeedback(); })),
                UI.Text(Asked[kind], 12, Look.Quiet), box, UI.Columns(new double[] { 0, 0, -1 }, add, what, UI.At(show, HorizontalAlignment.Left)), seen,
                UI.Wrapped("Opens GitHub in your browser with this filled in. It is public once you press Create there.", 11.5, Look.Quiet), UI.At(send, HorizontalAlignment.Right));
            send.Click += (s, e) =>
            {
                Browse(IssueAddress(Kinds[kind], Abouts[about], note, details ? facts : null));
                note = "";
                Key again = UI.Pill(null, "Write Another", OpenFeedback), done = UI.Pill(null, "Done", CloseQuestion, true);
                Over(UI.Stack(12, UI.Heavy(UI.Text("Your browser has it now", 17)), UI.Wrapped("Press Create there to send it. Nothing was sent from here.", 13, Look.Quiet), UI.At(UI.Row(8, again, done), HorizontalAlignment.Right)), 420, done);
            };
            Over(all, 480, box);
        }
    }
}
