using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;

namespace Boost
{
    /// <summary>Small parts the screens are put together from.</summary>
    public static class UI
    {
        public static readonly FontFamily Font = new FontFamily("Segoe UI Variable Text, Segoe UI");
        /// <summary>For figures and titles, where the letters stand closer.</summary>
        public static readonly FontFamily Large = new FontFamily("Segoe UI Variable Display, Segoe UI");
        public static readonly FontFamily Digits = new FontFamily("Cascadia Mono, Consolas");

        internal const string Ns = " xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'";
        public static readonly Style ThinScroll = (Style)XamlReader.Parse(
            "<Style TargetType='ScrollBar'" + Ns + "><Setter Property='MinWidth' Value='0'/><Setter Property='Width' Value='10'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'>" +
            "<Track x:Name='PART_Track' IsDirectionReversed='True'><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'>" +
            "<Border x:Name='t' Background='#70808080' CornerRadius='3' Margin='2'/><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='t' Property='Background' Value='#B0808080'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></ControlTemplate></Setter.Value></Setter></Style>");

        public static TextBlock Text(string s, double size = 13, Brush brush = null, bool bold = false)
        {
            return new TextBlock { Text = s, FontSize = size, FontFamily = size >= 17 ? Large : Font, Foreground = brush ?? Look.Ink, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
        }
        public static TextBlock Figure(string s, double size, Brush brush = null, bool bold = false)
        {
            TextBlock t = Text(s, size, brush);
            t.FontFamily = Digits;
            if (bold) t.FontWeight = FontWeights.Bold;
            return t;
        }
        public static TextBlock Heavy(TextBlock t) { t.FontWeight = FontWeights.Bold; return t; }
        public static TextBlock Medium(TextBlock t) { t.FontWeight = FontWeights.Medium; return t; }
        public static TextBlock Wrapped(string s, double size = 13, Brush brush = null, bool bold = false)
        {
            TextBlock t = Text(s, size, brush, bold);
            t.TextWrapping = TextWrapping.Wrap;
            t.TextTrimming = TextTrimming.None;
            return t;
        }
        /// <summary>For the eye only: a hint that repeats the name of the box it lies in.</summary>
        public static TextBlock Hint(string s, double size = 12.5) { return new Silent { Text = s, FontSize = size, FontFamily = Font, Foreground = Look.Quiet, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false }; }
        private sealed class Silent : TextBlock { protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() { return null; } }

        public static Mark Icon(string sign, double size, Brush brush = null, double weight = 1.9) { return new Mark(sign, size, brush ?? Look.Ink, weight); }
        /// <summary>A sign on a small tile in its own colour.</summary>
        public static Border Tile(string sign, double size, Brush ink, Brush back, double tile = 30, double radius = 9)
        {
            Mark m = Icon(sign, size, ink);
            m.HorizontalAlignment = HorizontalAlignment.Center;
            return new Border { Width = tile, Height = tile, CornerRadius = new CornerRadius(radius), Background = back, Child = m, VerticalAlignment = VerticalAlignment.Center };
        }
        /// <summary>One word about a row: Paused, Kept.</summary>
        public static Border Tag(string word, Brush ink, Brush back)
        {
            return new Border { Child = Text(word, 9, ink, true), Padding = new Thickness(6, 1, 6, 2), CornerRadius = new CornerRadius(Look.Matte ? 4 : 8), Background = back, Margin = new Thickness(6, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
        }

        public static Glass Card(UIElement child, double padding = 16, Brush fill = null)
        {
            var g = new Glass { Child = child, Padding = new Thickness(padding), Radius = Look.Large };
            if (fill != null) { g.Fill = fill; g.Background = fill; }
            return g;
        }
        /// <summary>A small capsule of glass, for the search, the switches and the tabs.</summary>
        public static Glass Capsule(UIElement child, double height, Thickness padding)
        {
            return new Glass { Child = child, Height = height, Padding = padding, Radius = Look.Round(height), Cover = 0.5, Lift = 0.4, VerticalAlignment = VerticalAlignment.Center };
        }

        /// <summary>For parts whose name is not theirs alone, like two files called setup.exe, or that change their name.</summary>
        public static T Id<T>(T part, string id) where T : DependencyObject { AutomationProperties.SetAutomationId(part, id); return part; }
        public static T Tip<T>(T part, string text) where T : FrameworkElement { part.ToolTip = text; return part; }

        public static Key Press(object content, string name, Action click, double radius = 10, Face face = Face.Ghost)
        {
            var b = new Key { Content = content, Radius = radius, Face = face };
            AutomationProperties.SetName(b, name);
            if (click != null) b.Click += (s, e) => click();
            System.Windows.Shell.WindowChrome.SetIsHitTestVisibleInChrome(b, true);
            return b;
        }
        /// <summary>A sign that does something, and says what when pointed at.</summary>
        public static Key Dot(string sign, string name, Action click, double size = 26, double glyph = 13, Brush ink = null)
        {
            Key b = Press(Icon(sign, glyph, ink ?? Look.Quiet), name, click, Look.Matte ? 6 : size / 2);
            b.Width = b.Height = size;
            b.ToolTip = name;
            return b;
        }
        /// <summary>A pill with a sign and a word. Filled is the one thing to do on a screen.</summary>
        public static Key Pill(string sign, string label, Action click, bool filled = false, double height = 31)
        {
            bool small = height < 28;
            Brush ink = filled ? Brushes.Black : Look.Ink;
            double size = small ? 11.5 : 13;
            var row = new StackPanel { Orientation = Orientation.Horizontal };
            if (sign != null) { Mark i = Icon(sign, small ? 10 : 12, ink, 2.2); i.Margin = new Thickness(0, 0, label == null ? 0 : 7, 0); row.Children.Add(i); }
            if (label != null) { TextBlock t = Text(label, size, ink, filled); if (!filled) Medium(t); row.Children.Add(t); }
            Key b = Press(row, label ?? "", click, Look.Round(height), filled ? Face.Accent : Face.Frost);
            b.Height = height;
            double side = label == null ? height / 3 : small ? 10 : 14;
            b.Padding = new Thickness(side, 0, side, 1);
            return b;
        }

        /// <summary>Another word on a pill that is there already.</summary>
        public static void Say(Key pill, string label)
        {
            ((StackPanel)pill.Content).Children.OfType<TextBlock>().First().Text = label;
            AutomationProperties.SetName(pill, label);
        }

        public static Tick Check(bool on, string name, Action<bool> changed, TickKind kind = TickKind.Box)
        {
            var c = new Tick(kind) { Changed = changed, IsChecked = on };
            AutomationProperties.SetName(c, name);
            return c;
        }

        /// <summary>Children side by side. A width is in pixels, 0 fits the content, and a negative one shares what is left.</summary>
        public static Grid Columns(double[] widths, params UIElement[] children)
        {
            var g = new Grid();
            for (int i = 0; i < widths.Length; i++)
            {
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = widths[i] > 0 ? new GridLength(widths[i]) : widths[i] == 0 ? GridLength.Auto : new GridLength(-widths[i], GridUnitType.Star) });
                if (i >= children.Length || children[i] == null) continue;
                var lines = children[i] as StackPanel;
                if (lines != null) lines.VerticalAlignment = VerticalAlignment.Center;
                Grid.SetColumn(children[i], i);
                g.Children.Add(children[i]);
            }
            return g;
        }
        public static StackPanel Stack(double gap, params UIElement[] children)
        {
            var s = new StackPanel();
            foreach (UIElement c in children.Where(c => c != null))
            {
                var f = (FrameworkElement)c;
                // Only this side: what a part keeps free on the others is its own.
                if (s.Children.Count > 0) f.Margin = new Thickness(f.Margin.Left, Math.Max(gap, f.Margin.Top), f.Margin.Right, f.Margin.Bottom);
                s.Children.Add(c);
            }
            return s;
        }
        public static StackPanel Row(double gap, params UIElement[] children)
        {
            var s = new StackPanel { Orientation = Orientation.Horizontal };
            foreach (UIElement c in children.Where(c => c != null))
            {
                if (s.Children.Count > 0) ((FrameworkElement)c).Margin = new Thickness(gap, 0, 0, 0);
                s.Children.Add(c);
            }
            return s;
        }
        public static T At<T>(T e, HorizontalAlignment h) where T : FrameworkElement { e.HorizontalAlignment = h; return e; }
        public static Border Rule() { return new Border { Height = 1, Background = Look.Line }; }

        /// <summary>The head of a panel: a sign on a tile, a title and what it shows.</summary>
        public static Grid Head(string sign, string title, TextBlock sub, UIElement right = null)
        {
            sub.FontSize = 11;
            sub.Foreground = Look.Quiet;
            StackPanel words = Stack(0, Heavy(Text(title, 14)), sub);
            words.Margin = new Thickness(10, 0, 8, 0);
            return Columns(new double[] { 0, -1, 0 }, Tile(sign, 13, Look.Brand, Look.NamedFill(Look.Accent, 0.18), 30, Look.Matte ? 6 : 9), words, right);
        }

        /// <summary>A menu in the colours of the window, with the keys and the reading aloud of a Windows one.</summary>
        public static ContextMenu Menu(IEnumerable<Item> items)
        {
            string card = Look.Card.ToString(), ink = Look.Ink.ToString(), quiet = Look.Quiet.ToString(), over = Look.Tint(0.12).ToString(), line = Look.Tint(0.14).ToString();
            var menu = (ContextMenu)XamlReader.Parse(
                "<ContextMenu" + Ns + " FontSize='12.5' Foreground='" + ink + "' FontFamily='Segoe UI Variable Text, Segoe UI'><ContextMenu.Template><ControlTemplate TargetType='ContextMenu'>" +
                "<Border Margin='10' Padding='5' CornerRadius='" + Look.Small + "' Background='" + card + "' BorderBrush='" + line + "' BorderThickness='1'><Border.Effect><DropShadowEffect BlurRadius='14' ShadowDepth='3' Direction='270' Opacity='0.4'/></Border.Effect>" +
                "<ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></Border></ControlTemplate></ContextMenu.Template><ContextMenu.Resources>" +
                "<Style TargetType='MenuItem'><Setter Property='Foreground' Value='" + ink + "'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'>" +
                "<Border x:Name='b' CornerRadius='6' Padding='6,5,14,6' Background='Transparent'><StackPanel Orientation='Horizontal'><Path x:Name='c' Width='16' Height='12' Margin='0,0,4,0' VerticalAlignment='Center' Data='M 3.5 6 L 6.5 9 L 12.5 2.5' Stroke='" + ink + "' StrokeThickness='1.6' Opacity='0'/>" +
                "<ContentPresenter ContentSource='Icon' VerticalAlignment='Center' Margin='0,0,8,0'/><ContentPresenter ContentSource='Header' VerticalAlignment='Center'/></StackPanel></Border>" +
                "<ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='b' Property='Background' Value='" + over + "'/></Trigger><Trigger Property='IsChecked' Value='True'><Setter TargetName='c' Property='Opacity' Value='1'/></Trigger>" +
                "<Trigger Property='IsEnabled' Value='False'><Setter Property='Foreground' Value='" + quiet + "'/><Setter TargetName='b' Property='Opacity' Value='0.6'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style></ContextMenu.Resources></ContextMenu>");
            foreach (Item i in items)
            {
                if (i == null) { menu.Items.Add(new Separator { Margin = new Thickness(6, 4, 6, 4), Background = Look.Tint(0.14) }); continue; }
                Item item = i;
                var m = new MenuItem { Header = item.Title, IsChecked = item.On, IsEnabled = item.Do != null };
                if (item.Sign != null) m.Icon = Icon(item.Sign, 12);
                m.Click += (s, e) => item.Do();
                menu.Items.Add(m);
            }
            return menu;
        }
        public sealed class Item
        {
            public string Title, Sign;
            public bool On;
            public Action Do;
            public Item(string title, Action act, string sign = null, bool on = false) { Title = title; Do = act; Sign = sign; On = on; }
        }
        /// <summary>Opens a menu under what was pressed.</summary>
        public static void Drop(FrameworkElement under, IEnumerable<Item> items)
        {
            ContextMenu m = Menu(items);
            m.PlacementTarget = under;
            m.Placement = PlacementMode.Bottom;
            m.IsOpen = true;
        }
        /// <summary>The menu of a row, at the pointer, or under the row when the keyboard asked for it.</summary>
        public static void OnMenu(FrameworkElement row, Func<IEnumerable<Item>> items)
        {
            // Without one of its own the row is never asked for a menu.
            row.ContextMenu = new ContextMenu();
            row.ContextMenuOpening += (s, e) =>
            {
                e.Handled = true;
                IEnumerable<Item> all = items();
                if (all == null) return;
                if (e.CursorLeft < 0) { Drop(row, all); return; }
                ContextMenu m = Menu(all);
                m.PlacementTarget = row;
                m.Placement = PlacementMode.MousePoint;
                m.HorizontalOffset = m.VerticalOffset = -8;       // the room its shadow has
                m.IsOpen = true;
            };
        }

        private static T Frozen<T>(T part) where T : Freezable { part.Freeze(); return part; }
        private static readonly ExponentialEase Settling = Frozen(new ExponentialEase { EasingMode = EasingMode.EaseOut, Exponent = 5 });
        public static void Glide(UIElement e, DependencyProperty p, double to, double seconds)
        {
            if (Look.Moves) e.BeginAnimation(p, new DoubleAnimation(to, TimeSpan.FromSeconds(seconds)) { EasingFunction = Settling });
            else { e.BeginAnimation(p, null); e.SetValue(p, to); }
        }
        /// <summary>A card of a freshly opened screen comes up into its place, one after the other.</summary>
        public static void Arrive(FrameworkElement e, int place)
        {
            if (!Look.Moves) return;
            var up = new TranslateTransform();
            e.RenderTransform = up;
            TimeSpan wait = TimeSpan.FromMilliseconds(45 * Math.Min(place, 10)), end = wait + TimeSpan.FromMilliseconds(480);
            // Frames and not a late start: until then the card would be seen in its place.
            Func<double, double, DoubleAnimationUsingKeyFrames> frames = (from, to) =>
            {
                var a = new DoubleAnimationUsingKeyFrames { FillBehavior = FillBehavior.Stop };
                a.KeyFrames.Add(new DiscreteDoubleKeyFrame(from, KeyTime.FromTimeSpan(TimeSpan.Zero)));
                a.KeyFrames.Add(new DiscreteDoubleKeyFrame(from, KeyTime.FromTimeSpan(wait)));
                a.KeyFrames.Add(new EasingDoubleKeyFrame(to, KeyTime.FromTimeSpan(end), Settling));
                return a;
            };
            e.BeginAnimation(UIElement.OpacityProperty, frames(0, 1));
            up.BeginAnimation(TranslateTransform.YProperty, frames(14, 0));
        }
    }

    /// <summary>
    /// Soft shadows and glows. Drawn once as a small picture and stretched in nine
    /// parts: the effect that comes with WPF redraws whole cards and blurs their text.
    /// </summary>
    internal static class Shade
    {
        private static readonly Dictionary<string, BitmapSource[]> Made = new Dictionary<string, BitmapSource[]>();

        public static void Draw(DrawingContext dc, Rect box, double radius, double blur, double down, Color color, double alpha)
        {
            if (box.Width < 4 || box.Height < 4 || alpha <= 0) return;
            int pad = (int)Math.Ceiling(blur * 1.5), full = (int)Math.Ceiling(2 * radius) + 2 * pad + 1;
            int w = Math.Min((int)box.Width, full), h = Math.Min((int)box.Height, full);
            string key = w + "|" + h + "|" + radius + "|" + blur + "|" + color + "|" + (int)(alpha * 100);
            BitmapSource[] nine;
            if (!Made.TryGetValue(key, out nine))
            {
                if (Made.Count > 200) Made.Clear();
                Made[key] = nine = Make(w, h, pad, radius, blur, color, alpha);
            }
            box.Offset(0, down);
            box.Inflate(pad, pad);
            double left = nine[0].PixelWidth, top = nine[0].PixelHeight, right = nine[8].PixelWidth, bottom = nine[8].PixelHeight;
            double[] xs = { box.X, box.X + left, Math.Max(box.X + left, box.Right - right), box.Right }, ys = { box.Y, box.Y + top, Math.Max(box.Y + top, box.Bottom - bottom), box.Bottom };
            // On whole pixels, or a hairline would show between the parts.
            dc.PushGuidelineSet(new GuidelineSet(xs, ys));
            for (int i = 0; i < 9; i++)
            {
                double pw = xs[i % 3 + 1] - xs[i % 3], ph = ys[i / 3 + 1] - ys[i / 3];
                if (pw > 0 && ph > 0) dc.DrawImage(nine[i], new Rect(xs[i % 3], ys[i / 3], pw, ph));
            }
            dc.Pop();
        }

        private static BitmapSource[] Make(int w, int h, int pad, double radius, double blur, Color color, double alpha)
        {
            int W = w + 2 * pad, H = h + 2 * pad;
            double r = Math.Min(radius, Math.Min(w, h) / 2.0);
            var cover = new float[W * H];
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                {
                    double px = x + 0.5, py = y + 0.5;
                    double dx = Math.Max(0, Math.Max(pad + r - px, px - (W - pad - r))), dy = Math.Max(0, Math.Max(pad + r - py, py - (H - pad - r)));
                    bool inside = px > pad && py > pad && px < W - pad && py < H - pad;
                    cover[y * W + x] = inside ? (float)Math.Max(0, Math.Min(1, r + 0.5 - Math.Sqrt(dx * dx + dy * dy))) : 0;
                }
            int spread = Math.Max(1, (int)Math.Round(blur / 2));
            for (int pass = 0; pass < 3; pass++) { cover = Look.Smear(cover, W, H, 1, spread, true); cover = Look.Smear(cover, W, H, 1, spread, false); }
            var pixels = new byte[W * H * 4];
            for (int i = 0; i < W * H; i++) { pixels[i * 4] = color.B; pixels[i * 4 + 1] = color.G; pixels[i * 4 + 2] = color.R; pixels[i * 4 + 3] = (byte)Math.Round(cover[i] * alpha * 255); }
            BitmapSource whole = Look.Bitmap(pixels, W, H);
            int[] xs = { 0, W / 2, W / 2 + 1, W }, ys = { 0, H / 2, H / 2 + 1, H };
            return Enumerable.Range(0, 9).Select(i =>
            {
                var part = new CroppedBitmap(whole, new Int32Rect(xs[i % 3], ys[i / 3], xs[i % 3 + 1] - xs[i % 3], ys[i / 3 + 1] - ys[i / 3]));
                part.Freeze();
                return (BitmapSource)part;
            }).ToArray();
        }
    }

    /// <summary>
    /// A card of frosted glass: the cloth right behind it, far out of focus, under a
    /// little of the card's own colour, with light on its edge. In matte it is a solid
    /// card with a lower edge, and in a high contrast theme a plain box.
    /// </summary>
    public class Glass : Border
    {
        public double Radius = 14, Cover = 0.42, Lift = 1;
        /// <summary>A solid face instead of glass: the white card, and the one in the accent colour.</summary>
        public Brush Fill;
        /// <summary>The accent a card is tinted with, or null.</summary>
        public string Tint;
        private Point place;
        /// <summary>Where the cloth lies, seen from the corner of the window.</summary>
        public static Rect Cloth = new Rect(0, 0, 1180, 800);

        public Glass() { Background = Look.Card; SnapsToDevicePixels = true; }

        /// <summary>
        /// Tells every card which piece of the cloth is behind it. Not while scrolling: a
        /// card keeps its piece then, as it does on the Mac.
        /// </summary>
        public static void Settle(Visual root) { Settle(root, root); }
        private static void Settle(Visual root, DependencyObject at)
        {
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(at); i++)
            {
                DependencyObject child = VisualTreeHelper.GetChild(at, i);
                var g = child as Glass;
                if (g != null && g.Fill == null && g.IsVisible)
                {
                    Point p = g.TransformToAncestor(root).Transform(new Point());
                    if (p != g.place) { g.place = p; g.InvalidateVisual(); }
                }
                Settle(root, child);
            }
        }

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            if (w <= 0 || h <= 0) return;
            var box = new Rect(0, 0, w, h);
            double r = Math.Min(Radius, Math.Min(w, h) / 2);
            if (Look.Contrast() != null) { dc.DrawRoundedRectangle(Background, new Pen(Look.Ink, 1), new Rect(0.5, 0.5, w - 1, h - 1), r, r); return; }
            if (Look.Matte)
            {
                if (Lift > 0) dc.DrawRoundedRectangle(Look.Side, null, new Rect(0, 2, w, h), r, r);
                dc.DrawRoundedRectangle(Background, null, box, r, r);
                if (Tint != null) dc.DrawRoundedRectangle(Look.NamedFill(Tint, 0.12), null, box, r, r);
                dc.DrawRoundedRectangle(null, new Pen(Tint != null ? Look.NamedFill(Tint, 0.3) : Look.Tint(0.07), 1), new Rect(0.5, 0.5, w - 1, h - 1), r, r);
                return;
            }
            if (Lift > 0) Shade.Draw(dc, box, r, 18, 9, Colors.Black, (Look.Dark ? 0.36 : 0.20) * Lift);
            if (Fill != null) dc.DrawRoundedRectangle(Shaded(Fill), null, box, r, r);
            else
            {
                dc.PushClip(new RectangleGeometry(box, r, r));
                dc.DrawImage(Look.Soft(), new Rect(Cloth.X - place.X, Cloth.Y - place.Y, Cloth.Width, Cloth.Height));
                dc.DrawRectangle(Look.Solid(((SolidColorBrush)Background).Color, Cover), null, box);
                if (Tint != null) dc.DrawRectangle(Look.NamedFill(Tint, 0.14), null, box);
                dc.DrawRectangle(Look.Dark ? SheenDark : SheenLight, null, box);
                dc.Pop();
            }
            Rim(dc, box, r, Tint);
        }

        /// <summary>A solid face with a little less light at its foot.</summary>
        internal static Brush Shaded(Brush fill)
        {
            Color c = ((SolidColorBrush)fill).Color, foot = Look.Blend(c, Look.Dark ? Colors.Black : Colors.White, 0.10);
            var b = new LinearGradientBrush(c, foot, new Point(0.4, 0.35), new Point(0.6, 1));
            b.Freeze();
            return b;
        }

        private static Brush Slant(Color color, Point from, Point to, params double[] stops)
        {
            var b = new LinearGradientBrush { StartPoint = from, EndPoint = to };
            for (int i = 0; i < stops.Length; i += 2) b.GradientStops.Add(new GradientStop(Look.Fade(color, stops[i + 1]), stops[i]));
            b.Freeze();
            return b;
        }
        private static readonly Point TopLeft = new Point(0, 0), BottomRight = new Point(1, 1);
        private static readonly Brush
            SheenDark = Slant(Colors.White, TopLeft, new Point(0.6, 0.9), 0, 0.08, 1, 0.012), SheenLight = Slant(Colors.White, TopLeft, new Point(0.6, 0.9), 0, 0.55, 1, 0),
            RimDark = Slant(Colors.White, TopLeft, BottomRight, 0, 0.36, 0.25, 0.14, 0.5, 0.08, 0.75, 0.14, 1, 0.46), RimLight = Slant(Colors.White, TopLeft, BottomRight, 0, 0.95, 0.4, 0.4, 0.6, 0.4, 1, 0.95),
            BandDark = Slant(Colors.White, TopLeft, new Point(0, 1), 0, 0.07, 0.5, 0, 1, 0.03);

        /// <summary>Light runs along the edge, brightest at the top left and again at the bottom right.</summary>
        internal static void Rim(DrawingContext dc, Rect box, double r, string tint = null)
        {
            if (Look.Dark && box.Height > 40) dc.DrawRoundedRectangle(null, new Pen(BandDark, 3), new Rect(box.X + 2, box.Y + 2, Math.Max(0, box.Width - 4), Math.Max(0, box.Height - 4)), Math.Max(0, r - 2), Math.Max(0, r - 2));
            if (!Look.Dark) dc.DrawRoundedRectangle(null, new Pen(Look.Solid(Colors.Black, 0.09), 1), new Rect(box.X - 0.5, box.Y - 0.5, box.Width + 1, box.Height + 1), r + 0.5, r + 0.5);
            var inner = new Rect(box.X + 0.5, box.Y + 0.5, Math.Max(0, box.Width - 1), Math.Max(0, box.Height - 1));
            dc.DrawRoundedRectangle(null, new Pen(Look.Dark ? RimDark : RimLight, 1), inner, r - 0.5, r - 0.5);
            if (tint != null) dc.DrawRoundedRectangle(null, new Pen(Look.NamedFill(tint, 0.35), 1), inner, r - 0.5, r - 0.5);
        }
    }

    public enum Face { Ghost, Frost, Accent, Ink }

    /// <summary>
    /// Every button. It draws its own face, so all of them light up, press in and show
    /// the keyboard's place in the same way.
    /// </summary>
    public class Key : Button
    {
        internal static readonly ControlTemplate Bare = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='ButtonBase'" + UI.Ns +
            "><ContentPresenter Margin='{TemplateBinding Padding}' HorizontalAlignment='{TemplateBinding HorizontalContentAlignment}' VerticalAlignment='{TemplateBinding VerticalContentAlignment}'/></ControlTemplate>");
        /// <summary>How much of the pointer's light is on it, from 0 to 1.</summary>
        public static readonly DependencyProperty HeatProperty = DependencyProperty.Register("Heat", typeof(double), typeof(Key), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        protected double Heat { get { return (double)GetValue(HeatProperty); } }
        public double Radius = 10;
        private Face face;
        public Face Face
        {
            get { return face; }
            set { face = value; Background = value == Face.Accent ? Look.BrandFill : value == Face.Ink ? Look.Ink : Look.Contrast() != null && value == Face.Frost ? Look.Card : Brushes.Transparent; InvalidateVisual(); }
        }
        private readonly ScaleTransform size = new ScaleTransform(1, 1);
        private readonly TranslateTransform sink = new TranslateTransform();
        protected virtual double Hovered { get { return 1; } }

        public Key()
        {
            Template = Bare;
            Background = Brushes.Transparent;
            BorderThickness = new Thickness(0);
            Foreground = Look.Ink;
            Cursor = Cursors.Hand;
            FocusVisualStyle = null;
            VerticalAlignment = VerticalAlignment.Center;
            VerticalContentAlignment = VerticalAlignment.Center;
            HorizontalContentAlignment = HorizontalAlignment.Center;
            RenderTransformOrigin = new Point(0.5, 0.5);
            RenderTransform = new TransformGroup { Children = { size, sink } };
            ToolTipService.SetShowOnDisabled(this, true);
        }

        protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e)
        {
            base.OnPropertyChanged(e);
            if (e.Property == IsMouseOverProperty) { UI.Glide(this, HeatProperty, IsMouseOver ? 1 : 0, 0.16); Press(); }
            else if (e.Property == IsPressedProperty) Press();
            else if (e.Property == IsKeyboardFocusedProperty) InvalidateVisual();
            else if (e.Property == IsEnabledProperty) Opacity = IsEnabled ? 1 : 0.45;
        }
        private void Press()
        {
            if (size == null) return;
            bool filled = Face == Face.Accent || Face == Face.Frost;
            double to = Look.Matte ? 1 : IsPressed ? (filled ? 0.965 : 0.95) : IsMouseOver ? Hovered : 1;
            var easing = new CubicEase { EasingMode = EasingMode.EaseOut };
            TimeSpan time = TimeSpan.FromMilliseconds(Look.Moves ? 140 : 1);
            size.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(to, time) { EasingFunction = easing });
            size.BeginAnimation(ScaleTransform.ScaleYProperty, new DoubleAnimation(to, time) { EasingFunction = easing });
            sink.Y = Look.Matte && filled && IsPressed ? 2 : 0;
        }

        /// <summary>Only for someone who uses the keys: a ring after every click would be noise.</summary>
        internal static bool ByKeys(UIElement e) { return e.IsKeyboardFocused && InputManager.Current.MostRecentInputDevice is KeyboardDevice; }
        internal static void Ring(DrawingContext dc, Rect box, double r) { dc.DrawRoundedRectangle(null, new Pen(Look.Ink, 2), new Rect(box.X + 1, box.Y + 1, Math.Max(0, box.Width - 2), Math.Max(0, box.Height - 2)), r, r); }

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            if (w <= 0 || h <= 0) return;
            var box = new Rect(0, 0, w, h);
            double r = Math.Min(Radius, Math.Min(w, h) / 2), heat = IsPressed ? 1.6 : Heat;
            // All of it can be hit, not only what is painted.
            dc.DrawRectangle(Brushes.Transparent, null, box);
            Paint(dc, box, r, heat);
            if (ByKeys(this)) Ring(dc, box, r);
        }
        protected virtual void Paint(DrawingContext dc, Rect box, double r, double heat)
        {
            var solid = Background as SolidColorBrush;
            bool shown = solid != null && solid.Color.A > 0;
            if (Look.Contrast() != null)
            {
                if (shown) dc.DrawRoundedRectangle(Background, null, box, r, r);
                if (Face == Face.Frost || heat > 0.5) dc.DrawRoundedRectangle(null, new Pen(Look.Ink, heat > 0.5 ? 2 : 1), new Rect(0.5, 0.5, Math.Max(0, box.Width - 1), Math.Max(0, box.Height - 1)), r, r);
                return;
            }
            var under = new Rect(0, 2, box.Width, box.Height);
            switch (Face)
            {
                case Face.Accent:
                    Color c = solid.Color;
                    if (Look.Matte) { if (sink.Y == 0) dc.DrawRoundedRectangle(Look.Side, null, under, r, r); dc.DrawRoundedRectangle(Background, null, box, r, r); }
                    else
                    {
                        Shade.Draw(dc, box, r, 9, 3, c, 0.42);
                        dc.DrawRoundedRectangle(new LinearGradientBrush(Look.Blend(c, Colors.White, 0.10), Look.Blend(c, Colors.Black, 0.10), 90), null, box, r, r);
                    }
                    if (heat > 0) dc.DrawRoundedRectangle(Look.Solid(Colors.White, 0.18 * Math.Min(1, heat)), null, box, r, r);
                    if (!Look.Matte) Glass.Rim(dc, box, r);
                    break;
                case Face.Frost:
                    if (Look.Matte)
                    {
                        if (sink.Y == 0) dc.DrawRoundedRectangle(Look.Side, null, under, r, r);
                        dc.DrawRoundedRectangle(Look.Card, null, box, r, r);
                        dc.DrawRoundedRectangle(Look.Tint(0.05 + 0.07 * heat), new Pen(Look.Tint(0.07), 1), box, r, r);
                        break;
                    }
                    dc.DrawRoundedRectangle(Look.Solid(Colors.White, Look.Dark ? 0.03 : 0.75), null, box, r, r);
                    dc.DrawRoundedRectangle(Look.Tint((Look.Dark ? 0.06 : 0.02) + 0.08 * heat), null, box, r, r);
                    Glass.Rim(dc, box, r);
                    break;
                default:
                    if (shown) dc.DrawRoundedRectangle(Background, null, box, r, r);
                    if (heat > 0) dc.DrawRoundedRectangle(shown && Face == Face.Ink ? Look.PaperTint(0.08 * heat) : Look.Tint(0.08 * heat), null, box, r, r);
                    break;
            }
        }
    }

    /// <summary>
    /// The one button the app is about. It glows in the accent colour, a streak of light
    /// runs over it now and then while the window is in use, and an arc turns around it
    /// while it works.
    /// </summary>
    public sealed class Hero : Key
    {
        private static readonly DependencyProperty StreakProperty = DependencyProperty.Register("Streak", typeof(double), typeof(Hero), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        private static readonly DependencyProperty TurnProperty = DependencyProperty.Register("Turn", typeof(double), typeof(Hero), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        private readonly System.Windows.Threading.DispatcherTimer now = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(7) };
        private readonly TextBlock label;
        private bool busy;
        protected override double Hovered { get { return 1.03; } }

        public Hero(Action click, double height = 36)
        {
            label = UI.Heavy(UI.Text("Free Memory", 13.5, Brushes.Black));
            Mark bolt = UI.Icon(Sign.Bolt, 12, Brushes.Black);
            bolt.Margin = new Thickness(0, 0, 7, 0);
            Content = UI.Row(0, bolt, label);
            label.Margin = new Thickness(0, 0, 0, 1);
            Height = height;
            Radius = Look.Round(height);
            Padding = new Thickness(18, 0, 18, 0);
            Face = Face.Accent;
            AutomationProperties.SetName(this, "Free Memory");
            ToolTip = "Reclaims idle memory without closing anything";
            Click += (s, e) => click();
            System.Windows.Shell.WindowChrome.SetIsHitTestVisibleInChrome(this, true);
            now.Tick += (s, e) => { Window w = Window.GetWindow(this); if (!busy && w != null && w.IsActive) Shine(false); };
            Loaded += (s, e) => { if (Look.Moves && !Look.Matte) now.Start(); };
            Unloaded += (s, e) => { now.Stop(); BeginAnimation(StreakProperty, null); BeginAnimation(TurnProperty, null); };
        }

        /// <summary>What it is doing, or null when it is ready.</summary>
        public string Busy
        {
            set
            {
                label.Text = value ?? "Free Memory";
                if (busy == (value != null)) return;
                busy = value != null;
                Shine(busy);
                BeginAnimation(TurnProperty, busy && Look.Moves ? new DoubleAnimation(0, 360, TimeSpan.FromSeconds(1.1)) { RepeatBehavior = RepeatBehavior.Forever } : null);
                InvalidateVisual();
            }
        }
        private void Shine(bool forever)
        {
            if (!Look.Moves || Look.Matte) { BeginAnimation(StreakProperty, null); return; }
            BeginAnimation(StreakProperty, new DoubleAnimation(0, 1, TimeSpan.FromSeconds(forever ? 1.2 : 1.1)) { FillBehavior = FillBehavior.Stop, RepeatBehavior = forever ? RepeatBehavior.Forever : new RepeatBehavior(1) });
        }

        protected override void Paint(DrawingContext dc, Rect box, double r, double heat)
        {
            if (Look.Matte || Look.Contrast() != null) base.Paint(dc, box, r, heat);
            else
            {
                Color c = ((SolidColorBrush)Background).Color;
                double streak = (double)GetValue(StreakProperty), swell = Math.Sin(streak * Math.PI), hot = Math.Min(1, heat);
                // Two glows that fade over each other: a new blur for every frame would cost far more.
                Shade.Draw(dc, box, r, 13, 0, c, 0.55);
                double more = Math.Max(hot, swell);
                if (more > 0.01) { dc.PushOpacity(more); Shade.Draw(dc, box, r, 20, 0, c, 0.6); dc.Pop(); }
                dc.DrawRoundedRectangle(new LinearGradientBrush(Look.Blend(c, Colors.White, 0.28 + 0.17 * hot), c, 90), null, box, r, r);
                if (streak > 0)
                {
                    var light = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) };
                    foreach (double[] s in new[] { new[] { 0, 0.0 }, new[] { 0.5, 0.75 }, new[] { 1, 0.0 } }) light.GradientStops.Add(new GradientStop(Look.Fade(Colors.White, s[1]), s[0]));
                    dc.PushClip(new RectangleGeometry(box, r, r));
                    dc.PushTransform(new SkewTransform(-18, 0));
                    dc.DrawRectangle(light, null, new Rect(-70 + (box.Width + 100) * streak, 0, 60, box.Height));
                    dc.Pop();
                    dc.Pop();
                }
                dc.DrawRoundedRectangle(null, new Pen(Look.Solid(Colors.White, 0.45), 1), new Rect(0.5, 0.5, box.Width - 1, box.Height - 1), r - 0.5, r - 0.5);
            }
            if (!busy) return;
            // A short stretch of the capsule 4 pixels outside, carried around it.
            var path = new Rect(-4, -4, box.Width + 8, box.Height + 8);
            double round = Math.Min(r + 4, path.Height / 2), length = 2 * (path.Width - 2 * round) + 2 * (path.Height - 2 * round) + 2 * Math.PI * round;
            var pen = new Pen(Look.Ink, 2.5) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, DashCap = PenLineCap.Round, DashStyle = new DashStyle(new[] { length * 0.22 / 2.5, length * 0.78 / 2.5 }, -(double)GetValue(TurnProperty) / 360 * length / 2.5) };
            dc.DrawRoundedRectangle(null, pen, path, round, round);
        }
    }

    public enum TickKind { Box, Round, Switch, Row }

    /// <summary>
    /// A box to tick, a switch, or a whole row that can be chosen. It tells of a person's
    /// own ticks and not of ones the program sets. Not with the Click event, which never
    /// comes when a screen reader or voice control does the ticking.
    /// </summary>
    public sealed class Tick : CheckBox
    {
        public static readonly DependencyProperty OnProperty = DependencyProperty.Register("On", typeof(double), typeof(Tick), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        public Action<bool> Changed;
        /// <summary>For a row: its colour once chosen. Lit is set by what stands for the same thing elsewhere, a tile on the map.</summary>
        public string Color = Look.Accent;
        private bool lit;
        public bool Lit { get { return lit; } set { if (lit != value) { lit = value; InvalidateVisual(); } } }
        private readonly TickKind kind;

        public Tick(TickKind kind)
        {
            this.kind = kind;
            Template = Key.Bare;
            FocusVisualStyle = null;
            Background = Brushes.Transparent;
            Foreground = Look.Ink;
            Cursor = Cursors.Hand;
            VerticalAlignment = VerticalAlignment.Center;
            if (kind == TickKind.Row) { HorizontalContentAlignment = HorizontalAlignment.Stretch; VerticalContentAlignment = VerticalAlignment.Center; }
            else { Width = kind == TickKind.Switch ? 44 : 30; Height = 30; }
        }
        protected override void OnToggle() { base.OnToggle(); if (Changed != null) Changed(IsChecked == true); }
        protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e)
        {
            base.OnPropertyChanged(e);
            if (e.Property == IsCheckedProperty) { if (IsLoaded) UI.Glide(this, OnProperty, IsChecked == true ? 1 : 0, 0.2); else SetValue(OnProperty, IsChecked == true ? 1.0 : 0.0); }
            else if (e.Property == IsMouseOverProperty || e.Property == IsKeyboardFocusedProperty) InvalidateVisual();
            else if (e.Property == IsEnabledProperty && kind != TickKind.Row) Opacity = IsEnabled ? 1 : 0.35;
        }

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, on = (double)GetValue(OnProperty);
            if (w <= 0 || h <= 0) return;
            var box = new Rect(0, 0, w, h);
            bool forced = Look.Contrast() != null;
            dc.DrawRectangle(Brushes.Transparent, null, box);
            if (kind == TickKind.Row)
            {
                if (on > 0) dc.DrawRectangle(forced ? null : Look.NamedFill(Color, 0.13 * on), null, box);
                if (IsEnabled && (IsMouseOver || Lit)) dc.DrawRectangle(Look.Tint(0.05), forced ? new Pen(Look.Ink, 1) : null, box);
                if (Key.ByKeys(this)) Key.Ring(dc, box, 6);
                return;
            }
            if (kind == TickKind.Switch)
            {
                var track = new Rect((w - 38) / 2, (h - 22) / 2, 38, 22);
                double r = Look.Matte ? 7 : 11;
                dc.DrawRoundedRectangle(Look.Tint(forced ? 0.3 : 0.16), forced ? new Pen(Look.Ink, 1) : null, track, r, r);
                if (on > 0) { dc.PushOpacity(on); dc.DrawRoundedRectangle(Look.BrandFill, null, track, r, r); dc.Pop(); }
                dc.DrawRoundedRectangle(forced ? Look.Ink : Brushes.White, new Pen(Look.Solid(Colors.Black, 0.15), 0.5), new Rect(track.X + 2 + 16 * on, track.Y + 2, 18, 18), r - 2, r - 2);
                if (Key.ByKeys(this)) Key.Ring(dc, new Rect(track.X - 4, track.Y - 4, 46, 30), r + 4);
                return;
            }
            Paint(dc, new Point(w / 2, h / 2), 16, on, kind == TickKind.Round, IsMouseOver);
            if (Key.ByKeys(this)) Key.Ring(dc, new Rect(w / 2 - 12, h / 2 - 12, 24, 24), 7);
        }
        internal static void Paint(DrawingContext dc, Point middle, double size, double on, bool round, bool hover)
        {
            var box = new Rect(middle.X - size / 2, middle.Y - size / 2, size, size);
            double r = round ? size / 2 : 4.5;
            if (on < 1) dc.DrawRoundedRectangle(Look.Tint(hover ? 0.10 : 0.04), new Pen(Look.Tint(hover ? 0.6 : 0.38), 1.3), new Rect(box.X + 0.65, box.Y + 0.65, size - 1.3, size - 1.3), r - 0.65, r - 0.65);
            if (on <= 0) return;
            dc.PushOpacity(on);
            dc.DrawRoundedRectangle(Look.BrandFill, null, box, r, r);
            double pad = size * 0.2;
            Sign.Draw(dc, Sign.Check, new Rect(box.X + pad, box.Y + pad, size - 2 * pad, size - 2 * pad), Brushes.Black, 3.8);
            dc.Pop();
        }
    }

    /// <summary>The round tick at the head of a row that is itself the thing to press.</summary>
    public sealed class RowTick : FrameworkElement
    {
        private bool on;
        public bool On { get { return on; } set { on = value; InvalidateVisual(); } }
        public RowTick(bool on) { this.on = on; Width = Height = 16; VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) { Tick.Paint(dc, new Point(8, 8), 16, on ? 1 : 0, true, false); }
    }

    /// <summary>A figure with its sign, what it is, and a small picture of it at the lower right.</summary>
    public sealed class StatCard : Glass
    {
        private readonly TextBlock value, about, detail;
        public StatCard(string sign, string title, FrameworkElement picture = null, Face face = Face.Ghost)
        {
            Radius = Look.Tile;
            Height = 108;
            Padding = new Thickness(14, 12, 14, 12);
            bool frost = face == Face.Ghost;
            if (!frost) { Fill = face == Face.Accent ? Look.BrandFill : Look.Ink; Background = Fill; }
            Brush ink = frost ? Look.Ink : face == Face.Accent ? Brushes.Black : Look.Paper;
            Func<double, Brush> less = a => Look.Contrast() != null ? ink : Look.Solid(((SolidColorBrush)ink).Color, a);
            Mark i = UI.Icon(sign, 14, frost ? Look.Brand : ink);
            TextBlock t = UI.Text(title, 12, frost ? Look.Quiet : less(0.8), true);
            t.Margin = new Thickness(8, 0, 0, 0);
            value = UI.Figure("", 21, ink, true);
            about = UI.Medium(UI.Text("", 10.5, frost ? Look.Quiet : less(0.85)));
            detail = UI.Figure("", 10.5, frost ? Look.Quiet : less(0.72));
            StackPanel foot = UI.Stack(0, about, detail);
            foot.VerticalAlignment = VerticalAlignment.Bottom;
            foot.HorizontalAlignment = HorizontalAlignment.Left;
            var all = new Grid();
            StackPanel head = UI.Stack(6, UI.Columns(new double[] { 0, -1 }, i, t), value);
            head.VerticalAlignment = VerticalAlignment.Top;
            all.Children.Add(head);
            Grid low = UI.Columns(new double[] { -1, 0 }, null, picture);
            foot.Margin = new Thickness(0, 0, 6, 0);
            low.Children.Insert(0, foot);
            low.VerticalAlignment = VerticalAlignment.Bottom;
            if (picture != null) picture.VerticalAlignment = VerticalAlignment.Bottom;
            all.Children.Add(low);
            Child = all;
        }
        public void Set(string figure, string what, string more = "")
        {
            value.Text = figure;
            about.Text = what;
            detail.Text = more;
            about.Visibility = what == "" ? Visibility.Collapsed : Visibility.Visible;
            detail.Visibility = more == "" ? Visibility.Collapsed : Visibility.Visible;
        }
    }

    /// <summary>The last readings as a handful of bars.</summary>
    public sealed class MiniBars : FrameworkElement
    {
        private readonly Brush ink;
        private double[] values = new double[0];
        public MiniBars(Brush ink) { this.ink = ink; Height = 24; }
        public void Set(double[] v) { if (Width >= 0 && values.SequenceEqual(v)) return; values = v; Width = v.Length == 0 ? 0 : v.Length * 8 - 3; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            for (int i = 0; i < values.Length; i++)
            {
                double tall = Math.Max(3, 24 * Math.Min(1, values[i]));
                dc.DrawRoundedRectangle(ink, null, new Rect(i * 8, 24 - tall, 5, tall), 1.5, 1.5);
            }
        }
    }

    /// <summary>Fifteen squares, as many filled as the share says.</summary>
    public sealed class DotGrid : FrameworkElement
    {
        private readonly Color ink;
        private double share;
        public DotGrid(Brush ink) { this.ink = ((SolidColorBrush)ink).Color; Width = 49.5; Height = 28.5; }
        public void Set(double s) { if (Math.Abs(s - share) < 0.002) return; share = s; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            int full = (int)Math.Round(share * 15);
            for (int i = 0; i < 15; i++) dc.DrawRoundedRectangle(Look.Solid(ink, i < full ? 0.62 : 0.18), null, new Rect(i % 5 * 10.5, i / 5 * 10.5, 7.5, 7.5), 2, 2);
        }
    }

    /// <summary>A thin bar that says how full something is.</summary>
    public sealed class Meterbar : FrameworkElement
    {
        private static readonly DependencyProperty ShownProperty = DependencyProperty.Register("Shown", typeof(double), typeof(Meterbar), new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsRender));
        private double value;
        private Brush fill;
        public Brush Track = Look.Faint;
        public double Radius = -1;
        public Meterbar(Brush fill, double height = 5) { this.fill = fill; Height = height; VerticalAlignment = VerticalAlignment.Center; }
        public void Set(double v, Brush brush = null)
        {
            v = double.IsNaN(v) ? 0 : Math.Max(0, Math.Min(1, v));
            if (brush != null && brush.ToString() != fill.ToString()) { fill = brush; InvalidateVisual(); }
            if (Math.Abs(v - value) < 0.002) return;
            // Only a change one can see glides. Dozens of these are on the screen, and each
            // gliding over a hair every second would keep the PC drawing all the time.
            bool seen = Math.Abs(v - value) >= 0.02;
            value = v;
            if (IsLoaded && seen) UI.Glide(this, ShownProperty, v, 0.5); else { BeginAnimation(ShownProperty, null); SetValue(ShownProperty, v); }
        }
        protected override void OnRender(DrawingContext dc)
        {
            double r = Radius >= 0 ? Radius : ActualHeight / 2, v = (double)GetValue(ShownProperty);
            dc.DrawRoundedRectangle(Track, null, new Rect(0, 0, ActualWidth, ActualHeight), r, r);
            if (v > 0) dc.DrawRoundedRectangle(fill, null, new Rect(0, 0, Math.Min(ActualWidth, Math.Max(ActualHeight, ActualWidth * v)), ActualHeight), r, r);
        }
    }

    /// <summary>One bar in several colours, for memory and for the disk.</summary>
    public sealed class Segments : FrameworkElement
    {
        private KeyValuePair<double, Brush>[] parts = new KeyValuePair<double, Brush>[0];
        public Segments(double height) { Height = height; }
        public void Set(IEnumerable<KeyValuePair<double, Brush>> p) { parts = p.Where(x => x.Key > 0).ToArray(); InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            double sum = parts.Sum(p => p.Key), x = 0;
            if (sum <= 0) return;
            dc.PushClip(new RectangleGeometry(new Rect(0, 0, ActualWidth, ActualHeight), ActualHeight / 2, ActualHeight / 2));
            foreach (KeyValuePair<double, Brush> p in parts)
            {
                double w = ActualWidth * p.Key / sum;
                // A gap after each, and none after the last, or the end would not be round.
                dc.DrawRectangle(p.Value, null, new Rect(x, 0, Math.Max(0, x + w > ActualWidth - 0.5 ? w : w - 2), ActualHeight));
                x += w;
            }
            dc.Pop();
        }
    }

    public sealed class Donut : FrameworkElement
    {
        private KeyValuePair<double, Brush>[] parts = new KeyValuePair<double, Brush>[0];
        public double Thick = 11;
        public Brush Track;
        public void Set(IEnumerable<KeyValuePair<double, Brush>> p) { parts = p.Where(x => x.Key > 0).ToArray(); InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            double sum = parts.Sum(p => p.Key), at = -90, r = Math.Min(ActualWidth, ActualHeight) / 2 - Thick / 2;
            if (sum <= 0 || r <= 0) return;
            var middle = new Point(ActualWidth / 2, ActualHeight / 2);
            if (Track != null) dc.DrawEllipse(null, new Pen(Track, Thick), middle, r, r);
            Func<double, Point> on = deg => new Point(middle.X + r * Math.Cos(deg * Math.PI / 180), middle.Y + r * Math.Sin(deg * Math.PI / 180));
            foreach (KeyValuePair<double, Brush> p in parts)
            {
                double sweep = 360 * p.Key / sum, gap = parts.Length == 1 ? 0 : Math.Min(1.6, sweep / 3);
                var g = new StreamGeometry();
                using (StreamGeometryContext c = g.Open())
                {
                    c.BeginFigure(on(at + gap), false, false);
                    c.ArcTo(on(at + Math.Min(sweep, 359.5) - gap), new Size(r, r), 0, sweep - 2 * gap > 180, SweepDirection.Clockwise, true, false);
                }
                dc.DrawGeometry(null, new Pen(p.Value, Thick), g);
                at += sweep;
            }
        }
    }

    /// <summary>How full a ring is, for the panel by the clock.</summary>
    public sealed class Ring : FrameworkElement
    {
        private double share;
        private string color = "Mint";
        public void Set(double s, string c) { share = Math.Max(0, Math.Min(1, s)); color = c; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            const double thick = 7;
            double r = Math.Min(ActualWidth, ActualHeight) / 2 - thick / 2;
            if (r <= 0) return;
            var middle = new Point(ActualWidth / 2, ActualHeight / 2);
            dc.DrawEllipse(null, new Pen(Look.Tint(0.10), thick), middle, r, r);
            if (share <= 0) return;
            double a = Math.Min(359.5, share * 360) * Math.PI / 180;
            var g = new StreamGeometry();
            using (StreamGeometryContext c = g.Open())
            {
                c.BeginFigure(new Point(middle.X, middle.Y - r), false, false);
                c.ArcTo(new Point(middle.X + r * Math.Sin(a), middle.Y - r * Math.Cos(a)), new Size(r, r), 0, share > 0.5, SweepDirection.Clockwise, true, false);
            }
            if (!Look.Matte) dc.DrawGeometry(null, new Pen(Look.NamedFill(color, 0.16), thick + 5) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, g);
            dc.DrawGeometry(null, new Pen(Look.NamedFill(color, 1), thick) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, g);
        }
    }

    /// <summary>
    /// Memory over time, the highest reading of each stretch. Amber where it was over
    /// 80% and coral over 90%, and no bar where Boost was not running.
    /// </summary>
    public sealed class Trend : FrameworkElement
    {
        private int[] points = new int[0];
        public string From = "";
        public void Set(int[] p, string from) { if (from == From && points.SequenceEqual(p)) return; points = p; From = from; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            const double left = 34, bottom = 20;
            double w = ActualWidth - left, h = ActualHeight - bottom - 6;
            if (w <= 0 || h <= 0) return;
            double dpi = VisualTreeHelper.GetDpi(this).PixelsPerDip;
            Func<string, double, FormattedText> label = (s, size) => new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(UI.Digits, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), size, Look.Quiet, dpi);
            for (int i = 0; i <= 4; i++)
            {
                double y = Math.Round(6 + h * i / 4);
                dc.DrawRectangle(Look.Tint(i == 4 ? 0.2 : 0.09), null, new Rect(left, y - 0.5, w, 1));
                FormattedText t = label(100 - i * 25 + "%", 9.5);
                dc.DrawText(t, new Point(left - 7 - t.Width, y - t.Height / 2));
            }
            dc.DrawText(label(From, 10), new Point(left, ActualHeight - 13));
            FormattedText now = label("now", 10);
            dc.DrawText(now, new Point(ActualWidth - now.Width, ActualHeight - 13));
            double step = points.Length == 0 ? 0 : w / points.Length, wide = Math.Max(2, step * 0.66);
            for (int i = 0; i < points.Length; i++)
            {
                if (points[i] < 0) continue;
                double tall = Math.Max(3, h * points[i] / 100), x = left + (i + 0.5) * step - wide / 2, y = 6 + h - tall, r = Math.Min(3, wide / 2);
                Color c = Look.Bright(points[i] > 90 ? "Coral" : points[i] > 80 ? Look.PeakName : Look.Accent);
                var fill = new LinearGradientBrush(c, Look.Fade(c, Look.Matte || Look.Contrast() != null ? 1 : 0.35), 90);
                var g = new StreamGeometry();
                using (StreamGeometryContext s = g.Open())
                {
                    s.BeginFigure(new Point(x, y + tall), true, true);
                    s.LineTo(new Point(x, y + r), false, false);
                    s.ArcTo(new Point(x + r, y), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false);
                    s.LineTo(new Point(x + wide - r, y), false, false);
                    s.ArcTo(new Point(x + wide, y + r), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false);
                    s.LineTo(new Point(x + wide, y + tall), false, false);
                }
                dc.DrawGeometry(fill, null, g);
            }
        }
    }
}
