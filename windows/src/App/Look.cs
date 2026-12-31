using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Boost
{
    /// <summary>
    /// The look of the Mac app: dark silk behind frosted cards, one white card and one in
    /// the accent colour, or the same screens in solid matte. The figures are the ones in
    /// Look.swift.
    /// </summary>
    public static class Look
    {
        public sealed class ThemeColors
        {
            public string Name, Accent;
            public double[] Base, Light;
            /// <summary>Matte: the ground and the card on dark, then both on light.</summary>
            public int[] Paint;
        }
        public static readonly ThemeColors[] Themes = {
            new ThemeColors { Name = "Silk", Accent = "Mint", Base = new[] { 0.035, 0.035, 0.036 }, Light = new[] { 1.0, 1.0, 1.0 }, Paint = new[] { 0x191816, 0x2A2825, 0xDEDBD4, 0xF5F3EF } },
            new ThemeColors { Name = "Midnight", Accent = "Sky", Base = new[] { 0.022, 0.036, 0.085 }, Light = new[] { 0.50, 0.68, 1.00 }, Paint = new[] { 0x121A2B, 0x1F2B43, 0xCFD7E3, 0xF0F3F8 } },
            new ThemeColors { Name = "Forest", Accent = "Lime", Base = new[] { 0.018, 0.050, 0.040 }, Light = new[] { 0.52, 0.95, 0.76 }, Paint = new[] { 0x10211A, 0x1C3329, 0xCDDAD1, 0xEFF4F0 } },
            new ThemeColors { Name = "Plum", Accent = "Rose", Base = new[] { 0.055, 0.026, 0.080 }, Light = new[] { 0.86, 0.60, 1.00 }, Paint = new[] { 0x221626, 0x342339, 0xDCD0DE, 0xF6F1F7 } },
            new ThemeColors { Name = "Ember", Accent = "Amber", Base = new[] { 0.075, 0.034, 0.022 }, Light = new[] { 1.00, 0.68, 0.46 }, Paint = new[] { 0x29180F, 0x3C261B, 0xE4D3C6, 0xF9F2EC } },
            new ThemeColors { Name = "Graphite", Accent = "Coral", Base = new[] { 0.105, 0.112, 0.125 }, Light = new[] { 0.82, 0.88, 1.00 }, Paint = new[] { 0x202428, 0x2F353B, 0xD2D5D8, 0xF2F3F5 } },
        };
        /// <summary>On black, and a deeper step that can be read on white.</summary>
        public static readonly Dictionary<string, Color[]> Accents = new Dictionary<string, Color[]> {
            { "Mint", new[] { C(0.24, 0.86, 0.63), C(0.02, 0.50, 0.36) } }, { "Sky", new[] { C(0.36, 0.73, 0.98), C(0.06, 0.42, 0.72) } },
            { "Violet", new[] { C(0.68, 0.57, 0.98), C(0.43, 0.29, 0.83) } }, { "Amber", new[] { C(0.98, 0.75, 0.31), C(0.55, 0.33, 0.02) } },
            { "Coral", new[] { C(1.00, 0.54, 0.44), C(0.72, 0.21, 0.12) } }, { "Rose", new[] { C(0.98, 0.55, 0.75), C(0.71, 0.13, 0.40) } },
            { "Lime", new[] { C(0.78, 0.90, 0.32), C(0.32, 0.42, 0.02) } }, { "Silver", new[] { C(0.84, 0.86, 0.90), C(0.30, 0.32, 0.37) } },
        };
        /// <summary>The same colours as paint, for matte.</summary>
        private static readonly Dictionary<string, Color[]> Pigments = new Dictionary<string, Color[]> {
            { "Mint", new[] { Hex(0x5FBF93), Hex(0x1B6647) } }, { "Sky", new[] { Hex(0x78ADDC), Hex(0x265B8A) } },
            { "Violet", new[] { Hex(0xAF9ADB), Hex(0x5E4A8C) } }, { "Amber", new[] { Hex(0xE5AB3F), Hex(0x775008) } },
            { "Coral", new[] { Hex(0xEC8866), Hex(0x9A3B20) } }, { "Rose", new[] { Hex(0xDE90AA), Hex(0x91355A) } },
            { "Lime", new[] { Hex(0xB2BF52), Hex(0x525E12) } }, { "Silver", new[] { Hex(0xC6C1B6), Hex(0x545048) } },
        };

        public static ThemeColors Theme = Themes[0];
        public static string Accent = "Mint";
        public static bool Dark = true, Matte, Simple;
        /// <summary>For pictures and tests: true, and everything is where it ends up at once. Null asks Windows.</summary>
        public static bool? Still;
        /// <summary>Whether things may move. Windows has a switch for people whom that bothers.</summary>
        public static bool Moves { get { return Still.HasValue ? !Still.Value : SystemParameters.ClientAreaAnimation; } }

        private static Color C(double r, double g, double b) { return Color.FromRgb(B(r), B(g), B(b)); }
        public static Color Hex(int v) { return Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v); }
        private static byte B(double v) { return (byte)Math.Round(Math.Max(0, Math.Min(1, v)) * 255); }
        public static Color Fade(Color c, double alpha) { return Color.FromArgb(B(alpha), c.R, c.G, c.B); }
        public static Color Blend(Color from, Color to, double part)
        {
            Func<byte, byte, byte> mix = (a, b) => (byte)Math.Round(a + (b - a) * part);
            return Color.FromRgb(mix(from.R, to.R), mix(from.G, to.G), mix(from.B, to.B));
        }
        /// <summary>The same colour is the same brush, so that setting it again draws nothing again.</summary>
        private static readonly System.Collections.Concurrent.ConcurrentDictionary<Color, SolidColorBrush> Made = new System.Collections.Concurrent.ConcurrentDictionary<Color, SolidColorBrush>();
        public static Brush Solid(Color c, double alpha = 1)
        {
            return Made.GetOrAdd(Fade(c, alpha), color => { var b = new SolidColorBrush(color); b.Freeze(); return b; });
        }

        /// <summary>
        /// The background and the text of a high contrast theme, or null without one. It
        /// wins over everything chosen in Boost: someone switched it on to be able to read.
        /// A test puts its own two colours here.
        /// </summary>
        public static Func<Color[]> Contrast = () => SystemParameters.HighContrast ? new[] { SystemColors.WindowColor, SystemColors.WindowTextColor } : null;
        /// <summary>Whether what is behind the text is dark, whoever decided that.</summary>
        public static bool OnDark { get { Color[] c = Contrast(); return c == null ? Dark : c[0].R * 0.3 + c[0].G * 0.59 + c[0].B * 0.11 < 128; } }
        private static readonly Color Bone = Hex(0xEBE6DB), Coal = Hex(0x1E1D1A);
        private static Color Front { get { Color[] c = Contrast(); return c != null ? c[1] : Matte ? (Dark ? Bone : Coal) : Dark ? Colors.White : Colors.Black; } }
        private static Color Back { get { Color[] c = Contrast(); return c != null ? c[0] : Matte ? (Dark ? Coal : Bone) : Dark ? Colors.Black : Colors.White; } }

        /// <summary>For text and marks. Bone and coal in matte.</summary>
        public static Brush Ink { get { return Solid(Front); } }
        /// <summary>For text that lies on Ink.</summary>
        public static Brush Paper { get { return Solid(Back); } }
        public static Brush Quiet { get { return Contrast() != null ? Ink : Solid(Front, Dark ? 0.62 : 0.66); } }
        /// <summary>A little of the ink, for fills and hairlines.</summary>
        public static Brush Tint(double alpha) { return Solid(Front, Contrast() == null ? alpha : Math.Max(0.2, alpha)); }
        public static Brush PaperTint(double alpha) { return Solid(Back, alpha); }
        public static Brush Faint { get { return Solid(Front, Contrast() != null ? 0.45 : 0.10); } }
        public static Brush Line { get { return Solid(Front, Contrast() != null ? 0.45 : 0.07); } }
        private static Color[] Pair(string accent) { return (Matte ? Pigments : Accents)[accent]; }
        public static Brush Brand { get { return Named(Accent); } }
        /// <summary>The accent at full strength, for fills with black text on them.</summary>
        public static Brush BrandFill { get { return NamedFill(Accent, 1); } }
        public static Color Bright(string accent) { return Pair(accent)[0]; }
        /// <summary>For the one that stands out, so never the accent itself.</summary>
        public static string PeakName { get { return Accent == "Amber" ? "Coral" : "Amber"; } }
        public static Brush Peak { get { return Named(PeakName); } }
        public static Brush Named(string accent) { return Solid(Pair(accent)[OnDark ? 0 : 1]); }
        public static Brush NamedFill(string accent, double alpha) { return Solid(Pair(accent)[0], alpha); }
        /// <summary>Orange that can be read as small text on white too.</summary>
        public static Brush Caution { get { return Solid(OnDark ? C(0.96, 0.68, 0.36) : C(0.62, 0.33, 0.02)); } }

        /// <summary>One scale of corners, so that a card, a pill and a row never disagree.</summary>
        public static double Small { get { return Matte ? 7 : 10; } }
        public static double Medium { get { return Matte ? 9 : 14; } }
        public static double Large { get { return Matte ? 12 : 20; } }
        public static double Tile { get { return Matte ? 11 : 16; } }
        /// <summary>For things as round as they are high. Matte keys keep a corner.</summary>
        public static double Round(double height) { return Matte ? 8 : height / 2; }

        private static Color Cloth(ThemeColors t, double step) { double[] b = t.Base, l = t.Light; return C(b[0] + l[0] * step, b[1] + l[1] * step, b[2] + l[2] * step); }
        public static Color Ground
        {
            get
            {
                Color[] forced = Contrast();
                double[] l = Theme.Light;
                return forced != null ? forced[0] : Matte ? Hex(Theme.Paint[Dark ? 0 : 2]) : Dark ? Cloth(Theme, 0) : C(0.875 + l[0] * 0.06, 0.875 + l[1] * 0.06, 0.875 + l[2] * 0.06);
            }
        }
        /// <summary>A card: the cloth, one step nearer to the light. Glass lies over it.</summary>
        public static Color CardColor
        {
            get
            {
                if (Contrast() != null) return Contrast()[0];
                double[] l = Theme.Light;
                return Matte ? Hex(Theme.Paint[Dark ? 1 : 3]) : Dark ? Cloth(Theme, 0.062) : C(0.955 + l[0] * 0.045, 0.955 + l[1] * 0.045, 0.955 + l[2] * 0.045);
            }
        }
        public static Brush Card { get { return Solid(CardColor); } }
        /// <summary>The lower edge of a matte key or card.</summary>
        public static Brush Side { get { return Solid(Colors.Black, Dark ? 0.42 : 0.17); } }
        /// <summary>A small piece of a theme, to choose it from.</summary>
        public static Brush Swatch(ThemeColors t)
        {
            var b = Matte ? new LinearGradientBrush(Hex(t.Paint[Dark ? 1 : 3]), Hex(t.Paint[Dark ? 0 : 2]), 90) : new LinearGradientBrush(Cloth(t, 0.42), Cloth(t, 0), new Point(1, 0), new Point(0.35, 0.8));
            b.Freeze();
            return b;
        }

        // Silk

        private const int W = 1000, H = 667;
        private static string madeFor, softFor;
        private static ImageSource made, soft;
        private static byte[] cloth;
        private static string Key { get { return Theme.Name + Dark; } }

        /// <summary>
        /// Folds of dark cloth with light along their edges. Hundreds of faint strokes
        /// add up to one smooth fold only if each is kept exactly, so they are added up
        /// in floating point, as on the Mac, and not drawn.
        /// </summary>
        public static ImageSource Silk()
        {
            if (madeFor == Key) return made;
            const int w = W, h = H;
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
            cloth = pixels;
            madeFor = Key;
            return made = Bitmap(pixels, w, h);
        }

        internal static BitmapSource Bitmap(byte[] pixels, int w, int h)
        {
            BitmapSource image = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, pixels, w * 4);
            image.Freeze();
            return image;
        }

        /// <summary>The same cloth far out of focus, for behind glass. Kept small: it has no detail to lose.</summary>
        public static ImageSource Soft()
        {
            if (softFor == Key) return soft;
            Silk();
            const int w = 300, h = 200;
            var from = new float[w * h * 3];
            for (int y = 0; y < h; y++)
                for (int x = 0; x < w; x++)
                {
                    int x0 = x * W / w, x1 = (x + 1) * W / w, y0 = y * H / h, y1 = (y + 1) * H / h;
                    for (int c = 0; c < 3; c++)
                    {
                        float sum = 0;
                        for (int j = y0; j < y1; j++) for (int i = x0; i < x1; i++) sum += cloth[(j * W + i) * 4 + c];
                        from[(y * w + x) * 3 + c] = sum / ((x1 - x0) * (y1 - y0));
                    }
                }
            for (int pass = 0; pass < 3; pass++) { from = Smear(from, w, h, 3, 9, true); from = Smear(from, w, h, 3, 9, false); }
            var pixels = new byte[w * h * 4];
            for (int i = 0; i < w * h; i++) { for (int c = 0; c < 3; c++) pixels[i * 4 + c] = (byte)Math.Round(from[i * 3 + c]); pixels[i * 4 + 3] = 255; }
            softFor = Key;
            return soft = Bitmap(pixels, w, h);
        }

        /// <summary>The mean of each point's neighbours along one direction. Three of these are as good as a real blur.</summary>
        internal static float[] Smear(float[] from, int w, int h, int channels, int r, bool across)
        {
            var to = new float[from.Length];
            int count = across ? w : h, lines = across ? h : w, step = across ? channels : w * channels, line = across ? w * channels : channels;
            for (int l = 0; l < lines; l++)
                for (int k = 0; k < channels; k++)
                {
                    int start = l * line + k;
                    Func<int, float> at = i => from[start + Math.Min(count - 1, Math.Max(0, i)) * step];
                    float sum = 0;
                    for (int i = -r; i <= r; i++) sum += at(i);
                    for (int i = 0; i < count; i++)
                    {
                        to[start + i * step] = sum / (2 * r + 1);
                        sum += at(i + r + 1) - at(i - r);
                    }
                }
            return to;
        }
    }
}
