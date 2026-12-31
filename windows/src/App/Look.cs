using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Boost
{
    /// <summary>
    /// The look of the Mac app: dark silk behind cards, one white card and one in the
    /// accent colour. The colours are the ones in Look.swift.
    /// </summary>
    public static class Look
    {
        public sealed class ThemeColors { public string Name, Accent; public double[] Base, Light; }
        public static readonly ThemeColors[] Themes = {
            new ThemeColors { Name = "Silk", Accent = "Mint", Base = new[] { 0.035, 0.035, 0.036 }, Light = new[] { 1.0, 1.0, 1.0 } },
            new ThemeColors { Name = "Midnight", Accent = "Sky", Base = new[] { 0.022, 0.036, 0.085 }, Light = new[] { 0.50, 0.68, 1.00 } },
            new ThemeColors { Name = "Forest", Accent = "Lime", Base = new[] { 0.018, 0.050, 0.040 }, Light = new[] { 0.52, 0.95, 0.76 } },
            new ThemeColors { Name = "Plum", Accent = "Rose", Base = new[] { 0.055, 0.026, 0.080 }, Light = new[] { 0.86, 0.60, 1.00 } },
            new ThemeColors { Name = "Ember", Accent = "Amber", Base = new[] { 0.075, 0.034, 0.022 }, Light = new[] { 1.00, 0.68, 0.46 } },
            new ThemeColors { Name = "Graphite", Accent = "Coral", Base = new[] { 0.105, 0.112, 0.125 }, Light = new[] { 0.82, 0.88, 1.00 } },
        };
        /// <summary>On black, and a deeper step that can be read on white.</summary>
        public static readonly Dictionary<string, Color[]> Accents = new Dictionary<string, Color[]> {
            { "Mint", new[] { C(0.24, 0.86, 0.63), C(0.02, 0.50, 0.36) } }, { "Sky", new[] { C(0.36, 0.73, 0.98), C(0.06, 0.42, 0.72) } },
            { "Violet", new[] { C(0.68, 0.57, 0.98), C(0.43, 0.29, 0.83) } }, { "Amber", new[] { C(0.98, 0.75, 0.31), C(0.55, 0.33, 0.02) } },
            { "Coral", new[] { C(1.00, 0.54, 0.44), C(0.72, 0.21, 0.12) } }, { "Rose", new[] { C(0.98, 0.55, 0.75), C(0.71, 0.13, 0.40) } },
            { "Lime", new[] { C(0.78, 0.90, 0.32), C(0.32, 0.42, 0.02) } }, { "Silver", new[] { C(0.84, 0.86, 0.90), C(0.30, 0.32, 0.37) } },
        };

        public static ThemeColors Theme = Themes[0];
        public static string Accent = "Mint";
        public static bool Dark = true, Matte, Simple;

        private static Color C(double r, double g, double b) { return Color.FromRgb(B(r), B(g), B(b)); }
        private static byte B(double v) { return (byte)Math.Round(Math.Max(0, Math.Min(1, v)) * 255); }
        public static Brush Solid(Color c, double alpha = 1)
        {
            var b = new SolidColorBrush(Color.FromArgb(B(alpha), c.R, c.G, c.B));
            b.Freeze();
            return b;
        }

        /// <summary>
        /// The background and the text of a high contrast theme, or null without one. It
        /// wins over everything chosen in Boost: someone switched it on to be able to read.
        /// A test puts its own two colours here.
        /// </summary>
        public static Func<Color[]> Contrast = () => SystemParameters.HighContrast ? new[] { SystemColors.WindowColor, SystemColors.WindowTextColor } : null;
        /// <summary>Whether what is behind the text is dark, whoever decided that.</summary>
        public static bool OnDark { get { Color[] c = Contrast(); return c == null ? Dark : c[0].R * 0.3 + c[0].G * 0.59 + c[0].B * 0.11 < 128; } }
        private static Color Front { get { Color[] c = Contrast(); return c != null ? c[1] : Dark ? Colors.White : Colors.Black; } }

        /// <summary>For text and marks.</summary>
        public static Brush Ink { get { return Solid(Front); } }
        /// <summary>For text that lies on Ink.</summary>
        public static Brush Paper { get { Color[] c = Contrast(); return Solid(c != null ? c[0] : Dark ? Colors.Black : Colors.White); } }
        public static Brush Quiet { get { return Contrast() != null ? Ink : Solid(Front, Dark ? 0.62 : 0.66); } }
        public static Brush Faint { get { return Solid(Front, Contrast() != null ? 0.45 : 0.10); } }
        public static Brush Line { get { return Solid(Front, Contrast() != null ? 0.45 : 0.09); } }
        public static Brush Brand { get { return Named(Accent); } }
        /// <summary>The accent at full strength, for fills with black text on them.</summary>
        public static Brush BrandFill { get { return Solid(Accents[Accent][0]); } }
        /// <summary>For the one that stands out, so never the accent itself.</summary>
        public static Brush Peak { get { return Named(Accent == "Amber" ? "Coral" : "Amber"); } }
        public static Brush Named(string accent) { return Solid(Accents[accent][OnDark ? 0 : 1]); }
        public static Brush NamedFill(string accent, double alpha) { return Solid(Accents[accent][0], alpha); }

        public static Color Ground
        {
            get { double[] b = Theme.Base, l = Theme.Light; Color[] forced = Contrast(); return forced != null ? forced[0] : Dark ? C(b[0], b[1], b[2]) : C(0.875 + l[0] * 0.06, 0.875 + l[1] * 0.06, 0.875 + l[2] * 0.06); }
        }
        public static Brush Card
        {
            get
            {
                if (Contrast() != null) return Solid(Contrast()[0]);
                double[] b = Theme.Base, l = Theme.Light;
                Color c = Dark ? C(b[0] + l[0] * 0.062, b[1] + l[1] * 0.062, b[2] + l[2] * 0.062) : C(0.955 + l[0] * 0.045, 0.955 + l[1] * 0.045, 0.955 + l[2] * 0.045);
                return Solid(c, Matte ? 1 : 0.86);
            }
        }

        private static string madeFor;
        private static ImageSource made;

        /// <summary>
        /// Folds of dark cloth with light along their edges. Hundreds of faint strokes
        /// add up to one smooth fold only if each is kept exactly, so they are added up
        /// in floating point, as on the Mac, and not drawn.
        /// </summary>
        public static ImageSource Silk()
        {
            string key = Theme.Name + Dark;
            if (madeFor == key) return made;
            const int w = 1000, h = 667;
            var sum = new float[w * h];
            double[][] folds = {
                new double[] { -100, 420, 420, 300, 820, 900, 1650, 1050, -100, 760, 380, 560, 900, 1010, 1650, 860, 0.30 },
                new double[] { 300, -80, 760, 260, 980, 420, 1650, 470, 180, -80, 700, 420, 1060, 650, 1650, 610, 0.34 },
                new double[] { -100, 40, 360, 80, 620, 330, 900, -100, -100, 260, 330, 300, 700, 240, 1010, -100, 0.24 },
                new double[] { 820, 1100, 960, 760, 1260, 640, 1650, 760, 620, 1100, 860, 700, 1240, 470, 1650, 560, 0.20 },
                new double[] { 980, -80, 1180, 160, 1380, 200, 1650, 120, 900, -80, 1130, 270, 1400, 340, 1650, 250, 0.26 },
            };
            const int steps = 620, along = 1300;
            const double scale = w / 1500.0;
            foreach (double[] f in folds)
                for (int k = 0; k <= steps; k++)
                {
                    double t = k / (double)steps;
                    double alpha = f[16] * (0.35 * Math.Pow(t, 2.2) + 0.65 * Math.Pow(t, 14)) * (Dark ? 0.30 : 0.24) * 260 / 620;
                    var p = new double[8];
                    for (int i = 0; i < 8; i++) p[i] = (f[i] + (f[i + 8] - f[i]) * t) * scale;
                    double lastX = p[0], lastY = p[1];
                    for (int i = 1; i <= along; i++)
                    {
                        double s = i / (double)along, r = 1 - s, a = r * r * r, b = 3 * r * r * s, c = 3 * r * s * s, d = s * s * s;
                        double x = a * p[0] + b * p[2] + c * p[4] + d * p[6], y = a * p[1] + b * p[3] + c * p[5] + d * p[7];
                        double ink = alpha * 2.4 * scale * Math.Sqrt((x - lastX) * (x - lastX) + (y - lastY) * (y - lastY));
                        lastX = x; lastY = y;
                        int ix = (int)Math.Floor(x), iy = (int)Math.Floor(y);
                        if (ix < 0 || iy < 0 || ix >= w - 1 || iy >= h - 1) continue;
                        double fx = x - ix, fy = y - iy;
                        // The Mac counts from the bottom.
                        int at = (h - 1 - iy) * w + ix;
                        sum[at] += (float)(ink * (1 - fx) * (1 - fy));
                        sum[at + 1] += (float)(ink * fx * (1 - fy));
                        if (at - w < 0) continue;
                        sum[at - w] += (float)(ink * (1 - fx) * fy);
                        sum[at - w + 1] += (float)(ink * fx * fy);
                    }
                }
            var pixels = new byte[w * h * 4];
            Color ground = Ground;
            double[] light = Dark ? Theme.Light : Theme.Light.Select(v => v * 0.45).ToArray();
            double[] from = { ground.B / 255.0, ground.G / 255.0, ground.R / 255.0 }, to = { light[2], light[1], light[0] };
            uint seed = 7;
            for (int i = 0; i < w * h; i++)
            {
                double cover = 1 - Math.Exp(-sum[i]);
                seed = unchecked(seed * 1664525 + 1013904223);
                // A little grain keeps the long gradients from showing steps.
                double grain = ((seed >> 30) - 1.0) / 255;
                for (int c = 0; c < 3; c++) pixels[i * 4 + c] = B(from[c] + (to[c] - from[c]) * cover + grain);
                pixels[i * 4 + 3] = 255;
            }
            BitmapSource image = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, pixels, w * 4);
            image.Freeze();
            madeFor = key;
            return made = image;
        }
    }

    /// <summary>Small parts the screens are put together from.</summary>
    public static class UI
    {
        public static readonly FontFamily Font = new FontFamily("Segoe UI Variable Display, Segoe UI");
        public static readonly FontFamily Digits = new FontFamily("Cascadia Mono, Consolas");
        /// <summary>The first comes with Windows 11, the second with 10. Only signs that both have are used.</summary>
        public static readonly FontFamily Icons = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");

        private const string Ns = " xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'";
        private static readonly ControlTemplate ButtonTemplate = (ControlTemplate)XamlReader.Parse(
            "<ControlTemplate TargetType='Button'" + Ns + "><Grid x:Name='g'>" +
            "<Border Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' CornerRadius='{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}'/>" +
            "<Border x:Name='over' Background='#808080' Opacity='0' CornerRadius='{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}'/>" +
            "<Border x:Name='focus' BorderBrush='{TemplateBinding Foreground}' BorderThickness='2' Opacity='0' CornerRadius='{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}'/>" +
            "<ContentPresenter Margin='{TemplateBinding Padding}' HorizontalAlignment='{TemplateBinding HorizontalContentAlignment}' VerticalAlignment='Center'/></Grid>" +
            "<ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='over' Property='Opacity' Value='0.16'/></Trigger>" +
            "<Trigger Property='IsPressed' Value='True'><Setter TargetName='over' Property='Opacity' Value='0.30'/></Trigger>" +
            "<Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='focus' Property='Opacity' Value='0.7'/></Trigger>" +
            "<Trigger Property='IsEnabled' Value='False'><Setter TargetName='g' Property='Opacity' Value='0.4'/></Trigger></ControlTemplate.Triggers></ControlTemplate>");
        private static readonly ControlTemplate CheckTemplate = (ControlTemplate)XamlReader.Parse(
            "<ControlTemplate TargetType='CheckBox'" + Ns + "><Grid Background='Transparent' Width='30' Height='30'>" +
            "<Border x:Name='box' Width='18' Height='18' CornerRadius='5' BorderThickness='1.5' BorderBrush='{TemplateBinding BorderBrush}'/>" +
            "<Border x:Name='on' Width='18' Height='18' CornerRadius='5' Background='{TemplateBinding Background}' Visibility='Collapsed'>" +
            "<Path Data='M 4.5 9 L 8 12.5 L 13.5 5.5' Stroke='{TemplateBinding Foreground}' StrokeThickness='2'/></Border></Grid>" +
            "<ControlTemplate.Triggers><Trigger Property='IsChecked' Value='True'><Setter TargetName='on' Property='Visibility' Value='Visible'/></Trigger>" +
            "<Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='box' Property='BorderThickness' Value='3'/><Setter TargetName='box' Property='Width' Value='24'/><Setter TargetName='box' Property='Height' Value='24'/></Trigger>" +
            "<Trigger Property='IsEnabled' Value='False'><Setter Property='Opacity' Value='0.35'/></Trigger></ControlTemplate.Triggers></ControlTemplate>");
        public static readonly Style ThinScroll = (Style)XamlReader.Parse(
            "<Style TargetType='ScrollBar'" + Ns + "><Setter Property='Width' Value='10'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'>" +
            "<Track x:Name='PART_Track' IsDirectionReversed='True'><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'>" +
            "<Border Background='#70808080' CornerRadius='3' Margin='2'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></ControlTemplate></Setter.Value></Setter></Style>");

        public static TextBlock Text(string s, double size = 13, Brush brush = null, bool bold = false)
        {
            return new TextBlock { Text = s, FontSize = size, Foreground = brush ?? Look.Ink, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
        }
        public static TextBlock Wrapped(string s, double size = 13, Brush brush = null)
        {
            TextBlock t = Text(s, size, brush);
            t.TextWrapping = TextWrapping.Wrap;
            t.TextTrimming = TextTrimming.None;
            return t;
        }
        /// <summary>For the eye only: a hint that repeats the name of the box it lies in.</summary>
        public static TextBlock Hint(string s) { return new Mark { Text = s, FontSize = 13, Foreground = Look.Quiet, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false }; }
        public static TextBlock Icon(string glyph, double size, Brush brush = null)
        {
            return new Mark { Text = glyph, FontFamily = Icons, FontSize = size, Foreground = brush ?? Look.Ink, VerticalAlignment = VerticalAlignment.Center };
        }
        /// <summary>Not there for a screen reader, which would read such a sign out as nonsense.</summary>
        private sealed class Mark : TextBlock { protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() { return null; } }

        public static Border Card(UIElement child, double padding = 16, Brush fill = null)
        {
            return new Border { Child = child, Padding = new Thickness(padding), CornerRadius = new CornerRadius(14), Background = fill ?? Look.Card, BorderBrush = Look.Faint, BorderThickness = new Thickness(1) };
        }

        /// <summary>For parts whose name is not theirs alone, like two files called setup.exe, or that change their name.</summary>
        public static T Id<T>(T part, string id) where T : DependencyObject { AutomationProperties.SetAutomationId(part, id); return part; }

        public static Button Press(object content, string name, Action click, double radius = 17)
        {
            var b = new Button { Content = content, Template = ButtonTemplate, Tag = new CornerRadius(radius), Background = Brushes.Transparent, BorderThickness = new Thickness(0), Foreground = Look.Ink, Cursor = System.Windows.Input.Cursors.Hand, FocusVisualStyle = null };
            AutomationProperties.SetName(b, name);
            b.Click += (s, e) => click();
            System.Windows.Shell.WindowChrome.SetIsHitTestVisibleInChrome(b, true);
            return b;
        }

        /// <summary>A pill with a sign and a word. Filled is the one thing to do on a screen.</summary>
        public static Button Pill(string glyph, string label, Action click, bool filled = false)
        {
            Brush ink = filled ? Brushes.Black : Look.Ink;
            var row = new StackPanel { Orientation = Orientation.Horizontal };
            if (glyph != null) { TextBlock i = Icon(glyph, 13, ink); i.Margin = new Thickness(0, 1, label == null ? 0 : 8, 0); row.Children.Add(i); }
            if (label != null) row.Children.Add(Text(label, 13, ink, true));
            Button b = Press(row, label ?? "", click);
            b.Height = 34;
            b.Padding = new Thickness(glyph != null && label == null ? 10 : 16, 0, glyph != null && label == null ? 10 : 16, 1);
            b.Background = filled ? Look.BrandFill : Look.Card;
            b.BorderBrush = Look.Faint;
            b.BorderThickness = new Thickness(1);
            b.Foreground = ink;
            return b;
        }

        /// <summary>
        /// Tells of a person's own ticks and not of ones the program sets. Not the Click
        /// event, which never comes when a screen reader or voice control does the ticking.
        /// </summary>
        private sealed class Tick : CheckBox
        {
            public Action<bool> Changed;
            protected override void OnToggle() { base.OnToggle(); Changed(IsChecked == true); }
        }

        public static CheckBox Check(bool on, string name, Action<bool> changed)
        {
            var c = new Tick { Changed = changed, IsChecked = on, Template = CheckTemplate, Background = Look.BrandFill, Foreground = Brushes.Black, BorderBrush = Look.Quiet, FocusVisualStyle = null, VerticalAlignment = VerticalAlignment.Center };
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
    }

    /// <summary>A thin bar that says how full something is.</summary>
    public sealed class Meterbar : FrameworkElement
    {
        private double value;
        private Brush fill;
        public Brush Track = Look.Faint;
        public Meterbar(Brush fill) { this.fill = fill; Height = 6; VerticalAlignment = VerticalAlignment.Center; }
        public void Set(double v, Brush brush = null)
        {
            v = double.IsNaN(v) ? 0 : Math.Max(0, Math.Min(1, v));
            if (Math.Abs(v - value) < 0.002 && (brush == null || Equals(brush.ToString(), fill.ToString()))) return;
            value = v;
            if (brush != null) fill = brush;
            InvalidateVisual();
        }
        protected override void OnRender(DrawingContext dc)
        {
            double r = ActualHeight / 2;
            dc.DrawRoundedRectangle(Track, null, new Rect(0, 0, ActualWidth, ActualHeight), r, r);
            if (value > 0) dc.DrawRoundedRectangle(fill, null, new Rect(0, 0, Math.Max(ActualHeight, ActualWidth * value), ActualHeight), r, r);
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
                dc.DrawRectangle(p.Value, null, new Rect(x, 0, Math.Max(0, w - 2), ActualHeight));
                x += w;
            }
            dc.Pop();
        }
    }

    public sealed class Donut : FrameworkElement
    {
        private KeyValuePair<double, Brush>[] parts = new KeyValuePair<double, Brush>[0];
        public void Set(IEnumerable<KeyValuePair<double, Brush>> p) { parts = p.Where(x => x.Key > 0).ToArray(); InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            double sum = parts.Sum(p => p.Key), at = -90, thick = 13, r = Math.Min(ActualWidth, ActualHeight) / 2 - thick / 2;
            if (sum <= 0 || r <= 0) return;
            var middle = new Point(ActualWidth / 2, ActualHeight / 2);
            Func<double, Point> on = deg => new Point(middle.X + r * Math.Cos(deg * Math.PI / 180), middle.Y + r * Math.Sin(deg * Math.PI / 180));
            foreach (KeyValuePair<double, Brush> p in parts)
            {
                double sweep = 360 * p.Key / sum, gap = Math.Min(2, sweep / 3);
                var g = new StreamGeometry();
                using (StreamGeometryContext c = g.Open())
                {
                    c.BeginFigure(on(at + gap), false, false);
                    c.ArcTo(on(at + Math.Min(sweep, 359.5) - gap), new Size(r, r), 0, sweep - 2 * gap > 180, SweepDirection.Clockwise, true, false);
                }
                dc.DrawGeometry(null, new Pen(p.Value, thick), g);
                at += sweep;
            }
        }
    }

    /// <summary>Memory over time. The highest bar stands out, and a gap is a time Boost was not running.</summary>
    public sealed class Trend : FrameworkElement
    {
        private int[] points = new int[0];
        public string From = "";
        public void Set(int[] p, string from) { points = p; From = from; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            const double left = 40, bottom = 22;
            double w = ActualWidth - left, h = ActualHeight - bottom - 8;
            if (w <= 0 || h <= 0) return;
            double dpi = VisualTreeHelper.GetDpi(this).PixelsPerDip;
            Func<string, FormattedText> label = s => new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(UI.Digits, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 11, Look.Quiet, dpi);
            var line = new Pen(Look.Line, 1);
            for (int i = 0; i <= 4; i++)
            {
                double y = 8 + h * i / 4;
                dc.DrawLine(line, new Point(left, y), new Point(ActualWidth, y));
                FormattedText t = label(100 - i * 25 + "%");
                dc.DrawText(t, new Point(left - 8 - t.Width, y - t.Height / 2));
            }
            dc.DrawText(label(From), new Point(left, ActualHeight - 14));
            FormattedText now = label("now");
            dc.DrawText(now, new Point(ActualWidth - now.Width, ActualHeight - 14));
            if (points.Length == 0) return;
            int top = Array.IndexOf(points, points.Max());
            double step = w / points.Length;
            for (int i = 0; i < points.Length; i++)
            {
                if (points[i] < 0) continue;
                double tall = Math.Max(2, h * points[i] / 100);
                Color c = ((SolidColorBrush)(i == top ? Look.Peak : Look.Brand)).Color;
                var fill = new LinearGradientBrush(c, Color.FromArgb(120, c.R, c.G, c.B), 90);
                dc.DrawRoundedRectangle(fill, null, new Rect(left + i * step + 1, 8 + h - tall, Math.Max(1, step - 3), tall), 2, 2);
            }
        }
    }
}
