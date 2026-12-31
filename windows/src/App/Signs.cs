using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Windows;
using System.Windows.Media;

namespace Boost
{
    /// <summary>
    /// The signs, drawn here and not taken from a font: Windows 10 and 11 ship different
    /// ones, and neither has a memory module or a sleeping moon. Each lies in a square of
    /// 24. What comes before the bar is a line, what comes after it is filled.
    /// </summary>
    public static class Sign
    {
        public const string
            Memory = "M4,7.5H20A1.7,1.7 0 0 1 21.7,9.2V14.8A1.7,1.7 0 0 1 20,16.5H4A1.7,1.7 0 0 1 2.3,14.8V9.2A1.7,1.7 0 0 1 4,7.5z M6.5,7.5V5.2 M10.2,7.5V5.2 M13.8,7.5V5.2 M17.5,7.5V5.2 M6.5,16.5V18.8 M10.2,16.5V18.8 M13.8,16.5V18.8 M17.5,16.5V18.8",
            Moon = "M18.3,15.8A7.9,7.9 0 1 1 8.8,5.6A6.6,6.6 0 0 0 18.3,15.8z M13,3.2H17.4L13,8.4H17.4 M18.6,9.6H21.6L18.6,13H21.6",
            Disk = "M6.4,5.6H17.6L21.4,13.4V16.8A1.7,1.7 0 0 1 19.7,18.5H4.3A1.7,1.7 0 0 1 2.6,16.8V13.4z M2.8,13.2H21.2 M17.8,15.9H17.9 M14.8,15.9H14.9 M6,15.9H11",
            Bolt = "|M14,1.8L4.6,13.4H10.8L9.4,22.2L19.4,9.8H12.8z",
            Search = "M10.4,3.8A6.6,6.6 0 1 0 10.41,3.8z M15.2,15.2L20.6,20.6",
            Sun = "M12,8.2A3.8,3.8 0 1 0 12.01,8.2z M12,2.6V4.6 M12,19.4V21.4 M2.6,12H4.6 M19.4,12H21.4 M5.3,5.3L6.8,6.8 M17.2,17.2L18.7,18.7 M5.3,18.7L6.8,17.2 M17.2,6.8L18.7,5.3",
            MoonFull = "M20.2,14.4A8.6,8.6 0 1 1 9.6,3.8A7,7 0 0 0 20.2,14.4z",
            Palette = "M12,3.2C6.8,3.2 2.6,7 2.6,12C2.6,17 6.8,20.8 11.4,20.8C13.4,20.8 14,19.4 13.4,17.9C12.7,16.2 13.8,14.8 15.6,14.8H18C20.2,14.8 21.4,13.4 21.4,11.4C21.4,6.6 17.2,3.2 12,3.2z|M7.1,10.3A1.4,1.4 0 1 0 7.11,10.3z M10.4,6.3A1.4,1.4 0 1 0 10.41,6.3z M15,6.6A1.4,1.4 0 1 0 15.01,6.6z M7.8,14.5A1.4,1.4 0 1 0 7.81,14.5z",
            Bubble = "M5,4.2H19A2.4,2.4 0 0 1 21.4,6.6V14.4A2.4,2.4 0 0 1 19,16.8H11.6L7.2,20.6V16.8H5A2.4,2.4 0 0 1 2.6,14.4V6.6A2.4,2.4 0 0 1 5,4.2z",
            Pulse = "M2.2,12.6H6.6L9.2,5L14,19L16.6,12.6H21.8",
            Monitor = "M4.4,4.2H19.6A1.8,1.8 0 0 1 21.4,6V14.6A1.8,1.8 0 0 1 19.6,16.4H4.4A1.8,1.8 0 0 1 2.6,14.6V6A1.8,1.8 0 0 1 4.4,4.2z M8,20H16 M12,16.4V20",
            Gauge = "M12,3A9,9 0 1 0 12.01,3z M12,13L8.4,7.6|M12,11.4A1.6,1.6 0 1 0 12.01,11.4z",
            Pie = "M12,3A9,9 0 1 0 12.01,3z M12,3V12L19,17.6",
            Layers = "M12,3L21.2,7.6L12,12.2L2.8,7.6z M2.8,12L12,16.6L21.2,12 M2.8,16.4L12,21L21.2,16.4",
            Pause = "|M6.4,4.6H10.2V19.4H6.4z M13.8,4.6H17.6V19.4H13.8z",
            Play = "|M7,4.2L19.4,12L7,19.8z",
            Close = "M5.6,5.6L18.4,18.4 M18.4,5.6L5.6,18.4",
            CloseRound = "M12,3A9,9 0 1 0 12.01,3z M8.8,8.8L15.2,15.2 M15.2,8.8L8.8,15.2",
            Pin = "M8.4,3.4H15.6 M9.6,3.4V9.4L6.4,12.8V14.4H17.6V12.8L14.4,9.4V3.4 M12,14.4V21",
            Pinned = "M8.4,3.4H15.6 M12,14.4V21|M9.6,3V9.4L6.4,12.8V14.4H17.6V12.8L14.4,9.4V3z",
            Refresh = "M19.8,12.6A7.8,7.8 0 1 1 17.2,6.2L18.6,7.4 M18.9,3V7.7H14.2",
            Bin = "M3.8,6.4H20.2 M9,6.4V3.6H15V6.4 M5.8,6.4L6.9,20.6H17.1L18.2,6.4 M9.9,10V17 M14.1,10V17",
            Box = "M12,2.6L20.4,7V17L12,21.4L3.6,17V7z M3.6,7L12,11.4L20.4,7 M12,11.4V21.4 M7.8,4.8L16.2,9.2",
            Hammer = "M12.6,8.4L4.2,16.8A1.9,1.9 0 0 0 6.9,19.5L15.3,11.1 M8.6,4.4C12,2.6 15.2,3.6 17.4,5.8L18.6,7L20.8,7.2L22,8.8L18.8,12L17.2,10.8L17,9.6L15.6,11.2L12.2,7.8C11.2,6.6 10,5.4 8.6,4.4z",
            File = "M6,2.8H13.6L18.8,8V19.4A1.8,1.8 0 0 1 17,21.2H7A1.8,1.8 0 0 1 5.2,19.4V3.6 M13.4,2.8V8.2H18.8",
            Chip = "M7.4,5.4H16.6A2,2 0 0 1 18.6,7.4V16.6A2,2 0 0 1 16.6,18.6H7.4A2,2 0 0 1 5.4,16.6V7.4A2,2 0 0 1 7.4,5.4z M9.6,9.6H14.4V14.4H9.6z M9,5.4V2.6 M12,5.4V2.6 M15,5.4V2.6 M9,21.4V18.6 M12,21.4V18.6 M15,21.4V18.6 M2.6,9H5.4 M2.6,12H5.4 M2.6,15H5.4 M18.6,9H21.4 M18.6,12H21.4 M18.6,15H21.4",
            Apps = "M9.4,3.4H7.8A4.4,4.4 0 0 0 3.4,7.8V9.4 M14.6,3.4H16.2A4.4,4.4 0 0 1 20.6,7.8V9.4 M3.4,14.6V16.2A4.4,4.4 0 0 0 7.8,20.6H9.4 M20.6,14.6V16.2A4.4,4.4 0 0 1 16.2,20.6H14.6",
            Window = "M4.8,4.4H19.2A2,2 0 0 1 21.2,6.4V17.6A2,2 0 0 1 19.2,19.6H4.8A2,2 0 0 1 2.8,17.6V6.4A2,2 0 0 1 4.8,4.4z M2.8,8.6H21.2",
            Tray = "M4.8,4.4H19.2A2,2 0 0 1 21.2,6.4V17.6A2,2 0 0 1 19.2,19.6H4.8A2,2 0 0 1 2.8,17.6V6.4A2,2 0 0 1 4.8,4.4z M2.8,15.4H21.2 M17.6,17.5H17.7 M14.6,17.5H14.7",
            Grid = "M4.6,3.6H9V9H3.6V4.6A1,1 0 0 1 4.6,3.6z M15,3.6H19.4A1,1 0 0 1 20.4,4.6V9H15z M3.6,15H9V20.4H4.6A1,1 0 0 1 3.6,19.4z M15,15H20.4V19.4A1,1 0 0 1 19.4,20.4H15z",
            Globe = "M12,3A9,9 0 1 0 12.01,3z M3,12H21 M12,3C6.6,8 6.6,16 12,21C17.4,16 17.4,8 12,3",
            Nodes = "M5,4.2A2.2,2.2 0 1 0 5.01,4.2z M19,4.2A2.2,2.2 0 1 0 19.01,4.2z M12,15.6A2.2,2.2 0 1 0 12.01,15.6z M7.2,6.4H16.8 M6.1,8.3L10.8,15.9 M17.9,8.3L13.2,15.9",
            Shell = "M4.8,4.4H19.2A2,2 0 0 1 21.2,6.4V17.6A2,2 0 0 1 19.2,19.6H4.8A2,2 0 0 1 2.8,17.6V6.4A2,2 0 0 1 4.8,4.4z M6.8,8.6L10.2,12L6.8,15.4 M12.4,15.4H16.6",
            Agent = "M7,7.4H17A2.6,2.6 0 0 1 19.6,10V16.4A2.6,2.6 0 0 1 17,19H7A2.6,2.6 0 0 1 4.4,16.4V10A2.6,2.6 0 0 1 7,7.4z M12,7.4V4 M2.2,12V14.8 M21.8,12V14.8 M9.6,15.8H14.4|M9.2,10.6A1.3,1.3 0 1 0 9.21,10.6z M14.8,10.6A1.3,1.3 0 1 0 14.81,10.6z M12,2.4A1.3,1.3 0 1 0 12.01,2.4z",
            Copy = "M9.4,8H18.4A1.8,1.8 0 0 1 20.2,9.8V19.4A1.8,1.8 0 0 1 18.4,21.2H9.4A1.8,1.8 0 0 1 7.6,19.4V9.8A1.8,1.8 0 0 1 9.4,8z M16.4,8V4.6A1.8,1.8 0 0 0 14.6,2.8H5.6A1.8,1.8 0 0 0 3.8,4.6V14.2A1.8,1.8 0 0 0 5.6,16H7.6",
            Power = "M12,2.8V11.4 M7.2,5.8A8.2,8.2 0 1 0 16.8,5.8",
            Folder = "M2.8,17.6V6.4A1.8,1.8 0 0 1 4.6,4.6H9L11.2,7H19.4A1.8,1.8 0 0 1 21.2,8.8V17.6A1.8,1.8 0 0 1 19.4,19.4H4.6A1.8,1.8 0 0 1 2.8,17.6z",
            FolderPlus = "M2.8,17.6V6.4A1.8,1.8 0 0 1 4.6,4.6H9L11.2,7H19.4A1.8,1.8 0 0 1 21.2,8.8V17.6A1.8,1.8 0 0 1 19.4,19.4H4.6A1.8,1.8 0 0 1 2.8,17.6z M12,10V16.4 M8.8,13.2H15.2",
            Down = "M12,4V20 M5.8,13.8L12,20L18.2,13.8",
            Up = "M12,20V4 M5.8,10.2L12,4L18.2,10.2",
            Next = "M8.8,4.8L16,12L8.8,19.2",
            Open = "M4.8,8.8L12,16L19.2,8.8",
            Info = "M12,3A9,9 0 1 0 12.01,3z M12,11V16.6|M12,6.7A1.2,1.2 0 1 0 12.01,6.7z",
            Help = "M12,3A9,9 0 1 0 12.01,3z M9.2,9.4C9.4,7.6 10.6,6.9 12,6.9C13.6,6.9 14.8,7.9 14.8,9.4C14.8,11.6 12,11.6 12,13.8|M12,15.6A1.2,1.2 0 1 0 12.01,15.6z",
            Warning = "M12,3.6L21.6,20.2H2.4z M12,9.4V14.4|M12,16A1.1,1.1 0 1 0 12.01,16z",
            Exclaim = "M12,3.6V14.2|M12,17.8A1.6,1.6 0 1 0 12.01,17.8z",
            Check = "M4.6,12.8L9.6,17.8L19.6,6.6",
            Seal = "M12,2.6L14.7,4.6H18.1L19.2,7.8L21.9,9.8L20.8,13L21.9,16.2L19.2,18.2L18.1,21.4H14.7L12,23.4 M12,2.6L9.3,4.6H5.9L4.8,7.8L2.1,9.8L3.2,13L2.1,16.2L4.8,18.2L5.9,21.4H9.3L12,23.4 M8.2,13.2L11,16L16,10.2",
            Sparkles = "|M10,4.6Q10.9,11.1 17.4,12Q10.9,12.9 10,19.4Q9.1,12.9 2.6,12Q9.1,11.1 10,4.6z M18.4,1.8Q18.9,5.3 22.4,5.8Q18.9,6.3 18.4,9.8Q17.9,6.3 14.4,5.8Q17.9,5.3 18.4,1.8z M18.4,15.4Q18.8,18 21.4,18.4Q18.8,18.8 18.4,21.4Q18,18.8 15.4,18.4Q18,18 18.4,15.4z",
            Battery = "M4.4,7H18A2.2,2.2 0 0 1 20.2,9.2V14.8A2.2,2.2 0 0 1 18,17H4.4A2.2,2.2 0 0 1 2.2,14.8V9.2A2.2,2.2 0 0 1 4.4,7z M22.4,10.6V13.4|M5,9.2H13.6V14.8H5z",
            Past = "M4,12A8.2,8.2 0 1 0 6.8,5.8L4.6,7.8 M4.4,3.2V8H9.2 M12,7.6V12.4L15.4,14.4",
            Health = "M5.6,3.6H18.4A2,2 0 0 1 20.4,5.6V18.4A2,2 0 0 1 18.4,20.4H5.6A2,2 0 0 1 3.6,18.4V5.6A2,2 0 0 1 5.6,3.6z M7.4,16.6H16.6 M14.2,8.2H16.6 M14.2,12H16.6|M9.3,13.2C7.4,11.8 6.6,10.7 6.6,9.4C6.6,8.4 7.3,7.6 8.1,7.6C8.6,7.6 9.1,7.9 9.3,8.4C9.5,7.9 10,7.6 10.5,7.6C11.3,7.6 12,8.4 12,9.4C12,10.7 11.2,11.8 9.3,13.2z",
            Shield = "M12,2.6L19.8,5.4V11.4C19.8,16.4 16.6,19.8 12,21.4C7.4,19.8 4.2,16.4 4.2,11.4V5.4z|M12,2.6V21.4C7.4,19.8 4.2,16.4 4.2,11.4V5.4z",
            Lock = "M7.8,11V7.8A4.2,4.2 0 0 1 16.2,7.8V11|M6.4,10.4H17.6A1.6,1.6 0 0 1 19.2,12V19.4A1.6,1.6 0 0 1 17.6,21H6.4A1.6,1.6 0 0 1 4.8,19.4V12A1.6,1.6 0 0 1 6.4,10.4z",
            More = "M12,3A9,9 0 1 0 12.01,3z|M7.8,10.8A1.2,1.2 0 1 0 7.81,10.8z M12,10.8A1.2,1.2 0 1 0 12.01,10.8z M16.2,10.8A1.2,1.2 0 1 0 16.21,10.8z",
            Alert = "M5.4,17.2V10.6A6.6,6.6 0 0 1 18.6,10.6V17.2L20.2,18.6H3.8z M9.8,18.8A2.2,2.2 0 0 0 14.2,18.8 M12,2.4V4",
            Brush = "M20.6,3.4C15.6,5 11.6,8.4 9.4,12.4L11.8,14.8C15.6,12.6 19,8.6 20.6,3.4z M9.2,12.6C6.6,12.4 5.2,14.2 5.2,16.4C5.2,18 4.4,19.2 3,19.8C6,21.4 11.4,20.4 11.6,15",
            Update = "M12,3A9,9 0 1 0 12.01,3z M12,7V16.6 M8,12.8L12,16.8L16,12.8",
            Person = "M12,3.4A4,4 0 1 0 12.01,3.4z M4.2,20.4C4.6,16.2 7.6,14 12,14C16.4,14 19.4,16.2 19.8,20.4",
            Minimize = "M5,12H19", Maximize = "M5.4,5.4H18.6V18.6H5.4z", Restore = "M4.6,8.2H15.8V19.4H4.6z M8.2,8.2V4.6H19.4V15.8H15.8";

        /// <summary>A cog with eight teeth, worked out and not typed in.</summary>
        public static readonly string Settings = Cog();
        private static string Cog()
        {
            var s = new StringBuilder("M");
            for (int i = 0; i < 8; i++)
                foreach (double[] p in new[] { new[] { -14.5, 7.1 }, new[] { -8.5, 9.6 }, new[] { 8.5, 9.6 }, new[] { 14.5, 7.1 } })
                {
                    double a = (i * 45 + p[0]) * Math.PI / 180;
                    if (s.Length > 1) s.Append("L");
                    s.AppendFormat(CultureInfo.InvariantCulture, "{0:0.##},{1:0.##}", 12 + p[1] * Math.Sin(a), 12 - p[1] * Math.Cos(a));
                }
            return s + "z M12,8.9A3.1,3.1 0 1 0 12.01,8.9z";
        }

        public static IEnumerable<string> All { get { return typeof(Sign).GetFields(BindingFlags.Public | BindingFlags.Static).Select(f => (string)f.GetValue(null)); } }

        private static readonly Dictionary<string, Geometry[]> Drawn = new Dictionary<string, Geometry[]>();
        /// <summary>The line and the filled part, either of which may be missing.</summary>
        public static Geometry[] Shapes(string sign)
        {
            Geometry[] both;
            if (Drawn.TryGetValue(sign, out both)) return both;
            both = sign.Split('|').Select(p => p == "" ? null : Geometry.Parse(p)).ToArray();
            foreach (Geometry g in both) if (g != null) g.Freeze();
            return Drawn[sign] = both;
        }

        public static void Draw(DrawingContext dc, string sign, Rect box, Brush brush, double weight = 1.9)
        {
            Geometry[] both = Shapes(sign);
            dc.PushTransform(new MatrixTransform(box.Width / 24, 0, 0, box.Height / 24, box.X, box.Y));
            var pen = new Pen(brush, weight) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round };
            if (both[0] != null) dc.DrawGeometry(null, pen, both[0]);
            // A hairline round the filled part gives it the same soft corners.
            if (both.Length > 1) dc.DrawGeometry(brush, new Pen(brush, 0.9) { LineJoin = PenLineJoin.Round }, both[1]);
            dc.Pop();
        }
    }

    /// <summary>One sign on a screen. A screen reader passes it by: the words beside it say it all.</summary>
    public sealed class Mark : FrameworkElement
    {
        private string sign;
        private Brush ink;
        private readonly double weight;
        public Mark(string sign, double size, Brush brush, double weight = 1.9)
        {
            this.sign = sign; ink = brush; this.weight = weight;
            // A letter's sign is a little larger than its letters.
            Width = Height = Math.Round(size * 1.22);
            VerticalAlignment = VerticalAlignment.Center;
            IsHitTestVisible = false;
        }
        public string Picture { get { return sign; } }
        public Brush Foreground { get { return ink; } set { if (ink == value) return; ink = value; InvalidateVisual(); } }
        public void Become(string other) { if (sign == other) return; sign = other; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc) { Sign.Draw(dc, sign, new Rect(0, 0, ActualWidth, ActualHeight), ink, weight); }
    }
}
