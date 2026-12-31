using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Threading;

namespace Boost
{
    /// <summary>
    /// Tells the people who make Boost what went wrong, by itself: a crash, a freeze, or a
    /// figure that cannot be true.
    ///
    /// Three rules, the same as on the Mac. Boost says so once on its first screen, and
    /// notes and sends nothing before that was on screen. One switch in Settings stops it.
    /// And a report holds what broke, the version, the Windows version and how much memory
    /// and how many processors the PC has: no name, no file, no list of apps, and nothing
    /// that ties two reports to the same PC. The words of an error are left out, because
    /// Windows likes to put a path in them.
    /// </summary>
    public sealed class Reports
    {
        public const string Address = "https://boost-reports.kernel-hunter.workers.dev/report";
        private const int Most = 5, Longest = 3000;

        private readonly string folder, about;
        private readonly Func<string, bool> post;
        private readonly object one = new object();
        private volatile bool on;
        private int sent;

        /// <param name="folder">Where a report waits until it could be sent.</param>
        /// <param name="post">Sends one, and says whether that is over and done with. Null sends nothing.</param>
        public Reports(string folder, string about, Func<string, bool> post) { this.folder = folder; this.about = about; this.post = post; }

        /// <summary>Allowed, and said before.</summary>
        public bool On { get { return on; } set { on = value; } }

        /// <summary>Two that differ only in their figures are one fault, and one is told once for each version.</summary>
        internal static string Signature(string kind, string what)
        {
            using (SHA256 sha = SHA256.Create())
                return string.Concat(sha.ComputeHash(Encoding.UTF8.GetBytes(Program.Version + "\n" + kind + "\n" + Regex.Replace(what, @"[0-9]+(\.[0-9]+)?", "#"))).Take(8).Select(b => b.ToString("x2")));
        }

        /// <summary>Any thread. Written down first, because after a crash there is no time to send.</summary>
        public void Note(string kind, string what, bool send = true)
        {
            if (!on) return;
            if (what.Length > Longest) what = what.Substring(0, Longest);
            try
            {
                lock (one)
                {
                    Directory.CreateDirectory(folder);
                    string file = Path.Combine(folder, Signature(kind, what));
                    if (File.Exists(file + ".sent") || File.Exists(file + ".txt") || Directory.GetFiles(folder).Length >= 100) return;
                    File.WriteAllText(file + ".txt", Json(kind, what));
                }
            }
            catch (IOException) { return; }
            catch (UnauthorizedAccessException) { return; }
            if (send) Task.Run(() => Send());
        }

        /// <summary>Quiet either way. What could not be sent is tried at the next start.</summary>
        public void Send()
        {
            if (!on || post == null) return;
            try
            {
                lock (one)
                {
                    if (!Directory.Exists(folder)) return;
                    foreach (string old in Directory.GetFiles(folder).Where(f => File.GetLastWriteTimeUtc(f) < DateTime.UtcNow.AddDays(-30))) File.Delete(old);
                    foreach (string file in Directory.GetFiles(folder, "*.txt"))
                    {
                        // Never a flood, whatever goes wrong.
                        if (!on || sent >= Most || !post(File.ReadAllText(file))) return;
                        sent++;
                        File.Move(file, Path.ChangeExtension(file, ".sent"));
                    }
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        /// <summary>The names are those of the Mac app, which the same service takes reports from.</summary>
        private string Json(string kind, string what)
        {
            Version w = Environment.OSVersion.Version;
            return "{\"app\":\"Boost\",\"version\":" + Quote(Program.Version) + ",\"macOS\":" + Quote("Windows " + w.Major + "." + w.Minor + "." + w.Build) + ",\"mac\":" + Quote(about) + ",\"kind\":" + Quote(kind) + ",\"what\":" + Quote(what) + "}";
        }
        internal static string Quote(string s)
        {
            var all = new StringBuilder("\"");
            foreach (char c in s)
                if (c == '"' || c == '\\') all.Append('\\').Append(c);
                else if (c < ' ' || c > '~') all.Append("\\u").Append(((int)c).ToString("x4"));
                else all.Append(c);
            return all.Append('"').ToString();
        }

        /// <summary>Which kind of error and in which functions, and not its words.</summary>
        internal static string Describe(Exception e)
        {
            var lines = new List<string>();
            for (; e != null && lines.Count < 40; e = e.InnerException)
            {
                lines.Add(e.GetType().FullName + " (0x" + e.HResult.ToString("x8") + ")");
                foreach (StackFrame f in (new StackTrace(e, false).GetFrames() ?? new StackFrame[0]).Take(14))
                {
                    MethodBase m = f.GetMethod();
                    if (m != null) lines.Add("  " + (m.DeclaringType == null ? "" : m.DeclaringType.FullName + ".") + m.Name);
                }
            }
            return string.Join("\n", lines);
        }

        public void Error(Exception e, bool send) { Note("crash", Describe(e), send); }
        /// <summary>The service knows crashes and freezes only, so the text says that this is neither.</summary>
        public void Odd(string what) { Note("crash", "Not a crash, a figure that cannot be true.\n" + what); }

        internal const double Frozen = 4;
        /// <summary>Asks the window every few seconds to answer. The clock stops while the PC sleeps, so that is no freeze.</summary>
        public void Watch(Dispatcher window, Func<string> screen)
        {
            var t = new Thread(() =>
            {
                while (!window.HasShutdownStarted)
                {
                    Thread.Sleep(5000);
                    double asked = Awake();
                    string at = "?";
                    try { window.Invoke(new Action(() => at = screen())); }
                    catch (OperationCanceledException) { return; }
                    catch (InvalidOperationException) { return; }
                    double waited = Awake() - asked;
                    if (waited >= Frozen) Note("freeze", "Did not answer for " + waited.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + " seconds, on the " + at + " screen");
                }
            }) { IsBackground = true, Name = "Watch" };
            t.Start();
        }
        private static double Awake() { ulong t; return Native.QueryUnbiasedInterruptTime(out t) ? t / 10000000.0 : 0; }

        /// <summary>The one connection beside the updates. True also when it was turned away for good.</summary>
        public static bool Post(string json)
        {
            try
            {
                ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                var request = (HttpWebRequest)WebRequest.Create(Address);
                request.Method = "POST";
                request.ContentType = "application/json";
                request.UserAgent = "Boost/" + Program.Version + " (Windows)";
                request.Timeout = request.ReadWriteTimeout = 15000;
                request.AllowAutoRedirect = false;
                byte[] body = Encoding.UTF8.GetBytes(json);
                request.ContentLength = body.Length;
                using (Stream to = request.GetRequestStream()) to.Write(body, 0, body.Length);
                using (var answer = (HttpWebResponse)request.GetResponse()) return (int)answer.StatusCode < 300;
            }
            catch (WebException e)
            {
                using (var answer = e.Response as HttpWebResponse) return answer != null && (int)answer.StatusCode >= 400 && (int)answer.StatusCode < 429;
            }
        }
    }
}
