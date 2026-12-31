using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace Boost
{
    /// <summary>What there is to say about an update.</summary>
    public enum News { None, Available, Downloading, Ready, Updated }

    /// <summary>
    /// Updates by itself, as the Mac app does with Sparkle. It looks when Boost opens, when
    /// you come back to it and every five minutes. A new version is fetched, checked and put
    /// in place while nobody is using Boost, which then comes back by the clock.
    ///
    /// Every version must be signed with the key of the maintainer, the same one as for the
    /// Mac. Its private half is on their Mac alone and not on GitHub, so whoever gets into
    /// the GitHub account still cannot send anyone a program. What is sent is one request
    /// for a small file, without anything that tells one PC from another.
    ///
    /// Everything here is called on the window's thread.
    /// </summary>
    public sealed class Updates
    {
        public const string Feed = "https://kernel-hunter.github.io/boost/windows-update.txt";
        /// <summary>The public half. ED_PUBLIC_KEY in Scripts/build.sh is the same.</summary>
        public const string Key = "QKKfpvfADDZDhLbEDTOZ4QKgc5EgHgxP3hGulato8T8=";

        private readonly Engine engine;
        private readonly string exe, feed;
        private readonly byte[] key;
        private readonly Version current;
        private DispatcherTimer timer;
        private DateTime? tried, failed;
        private Version failedVersion, putOff, toldOutside;
        /// <summary>The newest version, when it is newer than this one.</summary>
        private Release found;
        /// <summary>It lies beside Boost, checked. asked: somebody pressed Update for it.</summary>
        private bool ready, asked, swapped;

        public News News { get; private set; }
        public Version Newest { get; private set; }
        public DateTime? Checked { get; private set; }
        public string Problem { get; private set; }
        public bool Checking { get; private set; }
        /// <summary>Asked to restart while something is being cleaned: it waits for that.</summary>
        public bool Finishing { get; private set; }
        /// <summary>Boost lies where it may not replace itself, so somebody has to.</summary>
        public bool ByHand { get; private set; }
        /// <summary>Windows is shutting down. That is no moment to move programs.</summary>
        public bool Ending;
        internal Func<bool> InUse = () => Application.Current != null && Application.Current.Windows.Cast<Window>().Any(w => w.IsVisible);
        internal Action Leave = Program.Quit;

        public Updates(Engine engine) : this(engine, Program.Self, Feed, Key, new Version(Program.Version)) { }
        internal Updates(Engine engine, string exe, string feed, string key, Version current)
        {
            this.engine = engine; this.exe = exe; this.feed = feed; this.key = Convert.FromBase64String(key); this.current = current;
        }

        private string Fresh { get { return exe + ".new"; } }
        public bool Looks { get { return engine.Settings.Get("updateChecks", "1") == "1"; } set { engine.Settings.Set("updateChecks", value); if (value) Check(false); } }
        public bool Installs { get { return Looks && engine.Settings.Get("updateInstalls", "1") == "1"; } set { engine.Settings.Set("updateInstalls", value); if (Installs && found != null) Fetch(); } }
        public bool IsReady { get { return ready; } }
        public bool IsAvailable { get { return found != null; } }
        public string Notes { get { return found == null ? MainWindow.Home + "/releases" : found.Notes; } }

        public void Start()
        {
            if (engine.Sample) return;
            Tidy();
            string before = engine.Settings.Get("lastVersion", "");
            if (before != current.ToString())
            {
                engine.Settings.Set("lastVersion", current.ToString());
                if (before != "") { engine.Settings.Set("updatedAt", DateTime.UtcNow.Ticks.ToString()); Newest = current; Tell(News.Updated); engine.Touch(); }
            }
            timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(60) };
            timer.Tick += (s, e) => { InstallIfQuiet(); LookIfDue(); };
            timer.Start();
            LookIfDue();
        }

        /// <summary>On the timer, and when somebody comes back to Boost.</summary>
        public void LookIfDue() { if (timer != null && Looks && UpdateRules.IsDue(tried, DateTime.UtcNow)) Check(false); }

        /// <summary>byHand: somebody pressed the button, and is told whatever comes of it.</summary>
        public async void Check(bool byHand)
        {
            if (engine.Sample || Checking || News == News.Downloading || (!byHand && timer == null)) return;
            Checking = true;
            if (byHand) { Problem = null; putOff = null; engine.Touch(); }
            tried = DateTime.UtcNow;
            string before = Problem + found;
            try
            {
                Release r = await Task.Run(() => Release.Read(Encoding.UTF8.GetString(Get(feed, 100000))));
                // Somebody pressed Update meanwhile. What is being fetched is not to be forgotten under it.
                if (News == News.Downloading) return;
                Checked = DateTime.UtcNow;
                Problem = null;
                if (r == null || r.Version <= current) Forget();
                else if (found == null || !r.Version.Equals(found.Version) || !r.Signature.SequenceEqual(found.Signature)) { Forget(); found = r; Newest = r.Version; }
            }
            catch (WebException e)
            {
                var said = e.Response as HttpWebResponse;
                Problem = said == null ? "The update server could not be reached." : "The update server answered with error " + (int)said.StatusCode + ".";
            }
            catch (IOException) { Problem = "The update server could not be reached."; }
            catch (FormatException) { Problem = "The answer of the update server could not be read."; }
            finally { Checking = false; }
            if (News == News.Downloading) return;
            if (found != null && !ready)
            {
                bool again = !found.Version.Equals(failedVersion) || UpdateRules.TriesAgain(failed, DateTime.UtcNow);
                if (Installs && !ByHand && (byHand || again)) { Fetch(); return; }
                if (!Installs && News != News.Available) { Tell(News.Available); TellOutside(); }
            }
            if (byHand || before != Problem + found) engine.Touch();
        }

        private void Forget()
        {
            if (News != News.Updated) News = News.None;
            found = null;
            ready = asked = ByHand = false;
        }

        /// <summary>Fetches the newest version and lays it beside Boost, if it is what it claims to be.</summary>
        public async void Fetch(bool byHand = false)
        {
            if (engine.Sample || found == null || ready || News == News.Downloading) return;
            Release r = found;
            Problem = null;
            if (byHand) { asked = true; putOff = null; }
            News = News.Downloading;
            engine.Touch();
            string wrong = "Boost " + r.Version + " could not be downloaded.";
            try
            {
                await Task.Run(() =>
                {
                    byte[] program = Get(r.Url, r.Length);
                    if (!IsGood(program, r)) throw new FormatException();
                    File.WriteAllBytes(Fresh, program);
                    if (!IsThisVersion(Fresh, r)) { File.Delete(Fresh); throw new FormatException(); }
                });
                ready = true;
                wrong = null;
            }
            catch (WebException) { }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { ByHand = true; wrong = null; }
            catch (FormatException) { wrong = "Boost " + r.Version + " was refused, because it is not what its maker signed."; }
            finally { News = News.None; }
            Problem = wrong;
            failed = ready ? (DateTime?)null : DateTime.UtcNow;
            failedVersion = ready ? null : r.Version;
            if (ready) { Tell(News.Ready); TellOutside(); }
            else if (ByHand || !Installs) { Tell(News.Available); TellOutside(); }
            engine.Touch();
        }

        /// <summary>The right size, and signed. Nothing else about it is believed before that.</summary>
        internal bool IsGood(byte[] program, Release r) { return program.Length == r.Length && Ed25519.Verify(r.Signature, program, key); }

        /// <summary>
        /// Says itself that it is Boost, and the version the feed promised. Or somebody who can
        /// write the feed but not sign could offer an old version, with its old faults, as new.
        /// </summary>
        internal static bool IsThisVersion(string file, Release r)
        {
            FileVersionInfo i = FileVersionInfo.GetVersionInfo(file);
            return i.ProductName == "Boost" && new Version(i.FileMajorPart, i.FileMinorPart, i.FileBuildPart).Equals(r.Version);
        }

        // MARK: Saying so

        private void Tell(News news)
        {
            if (news != News.Updated && Newest.Equals(putOff)) return;
            News = news;
            if (news != News.Updated) return;
            var gone = new DispatcherTimer { Interval = TimeSpan.FromSeconds(12) };
            gone.Tick += (s, e) => { gone.Stop(); if (News == News.Updated) { News = News.None; engine.Touch(); } };
            gone.Start();
        }

        /// <summary>"Later" is for one version. The next one is told again.</summary>
        public void Later()
        {
            if (News != News.Updated) putOff = Newest;
            News = News.None;
            Finishing = false;
            engine.Touch();
        }

        private void TellOutside()
        {
            if (Newest.Equals(toldOutside) || Newest.Equals(putOff) || !UpdateRules.Notifies(engine.IsActive(), IsQuiet)) return;
            toldOutside = Newest;
            engine.Tell("Boost " + Newest + " is " + (ready ? "ready" : "available"), ready ? "Restart Boost to use it. It takes a few seconds." : "Open Boost to get it.");
        }

        public string Status(DateTime now)
        {
            if (News == News.Downloading) return "Downloading Boost " + Newest;
            if (Problem != null) return Problem;
            if (ready) return "Boost " + Newest + " is ready to install";
            if (ByHand) return "Boost " + Newest + " is available. Boost may not change the folder it is in, so this one has to be downloaded.";
            if (found != null) return "Boost " + Newest + " is available";
            if (Checked == null) return Checking ? "Checking…" : "Not checked yet";
            string last = "Last checked " + Format.Ago(now - Checked.Value) + " ago.";
            long ticks;
            if (!long.TryParse(engine.Settings.Get("updatedAt", ""), out ticks) || ticks <= 0 || ticks > now.Ticks) return "Boost is up to date. " + last;
            return "Updated " + Format.Ago(now - new DateTime(ticks, DateTimeKind.Utc)) + " ago. " + last;
        }

        /// <summary>For the pictures and the tests.</summary>
        internal void Pretend(News news, Version version)
        {
            News = news; Newest = version;
            found = news == News.None || news == News.Updated ? null : new Release { Version = version, Notes = MainWindow.Home };
            ready = news == News.Ready;
        }

        // MARK: Installing

        /// <summary>
        /// A window in the taskbar is one you mean to come back to. And what is paused would
        /// be woken by the restart, which nobody asked for.
        /// </summary>
        internal bool IsQuiet { get { return UpdateRules.InstallsNow(ready, Installs, InUse(), engine.Busy != null || engine.Disk.Scanning || engine.AnyPaused); } }

        internal void InstallIfQuiet() { if (IsQuiet && !Ending) Restart(true); }

        /// <summary>The window comes back with the new version. A cleanup is not cut off.</summary>
        public async void RestartNow()
        {
            if (engine.Sample || !ready || Finishing) return;
            Problem = null;
            if (engine.Busy != null)
            {
                Finishing = true;
                engine.Touch();
                while (Finishing && engine.Busy != null) await Task.Delay(300);
                if (!Finishing) return;
                Finishing = false;
            }
            Restart(false);
        }

        private void Restart(bool quietly)
        {
            string old = Swap();
            if (old == null) { engine.Touch(); return; }
            try
            {
                using (Process me = Process.GetCurrentProcess())
                using (Process.Start(new ProcessStartInfo(exe, "--updated " + me.Id + (quietly ? " --background" : "")) { UseShellExecute = false })) { }
            }
            catch (System.ComponentModel.Win32Exception)
            {
                // A virus scanner would not have it. Then the old one stays.
                swapped = false;
                try { File.Move(exe, Fresh); File.Move(old, exe); } catch (IOException) { } catch (UnauthorizedAccessException) { }
                Refuse("Windows did not start Boost " + Newest + ", so this version stays.");
                engine.Touch();
                return;
            }
            Leave();
        }

        /// <summary>On the way out, so that the next start is the new version.</summary>
        public void InstallAtExit() { if (ready && (Installs || asked) && !Ending && !swapped) Swap(); }

        /// <summary>
        /// Puts the new version in the place of this one and says where this one went, or null.
        /// Windows does not let a running program be deleted, but it does let it be renamed.
        /// </summary>
        internal string Swap()
        {
            string old = exe + "." + DateTime.UtcNow.Ticks + ".old";
            try
            {
                // Once more: it has been lying on the disk since.
                if (!IsGood(File.ReadAllBytes(Fresh), found)) { File.Delete(Fresh); Refuse("Boost " + Newest + " was changed after it was downloaded, and was not installed."); return null; }
                File.Move(exe, old);
                try { File.Move(Fresh, exe); }
                catch { File.Move(old, exe); throw; }
                swapped = true;
                return old;
            }
            catch (FileNotFoundException) { Refuse("Boost " + Newest + " is gone from the disk. A virus scanner may have taken it."); }
            catch (IOException) { Problem = "Boost " + Newest + " could not be put in place just now. Another program is using the file."; }
            catch (UnauthorizedAccessException) { Problem = "Boost " + Newest + " could not be put in place. Boost may not change the folder it is in."; }
            return null;
        }

        private void Refuse(string why)
        {
            Problem = why;
            ready = false;
            News = News.None;
            failed = DateTime.UtcNow;
            failedVersion = Newest;
        }

        /// <summary>What an update left behind. One that is still running goes the next time.</summary>
        internal void Tidy()
        {
            try
            {
                foreach (string f in Directory.GetFiles(Path.GetDirectoryName(exe), Path.GetFileName(exe) + ".*").Where(IsOurs))
                    try { File.Delete(f); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        /// <summary>Only the two names made above: a Boost.exe.config or somebody's Boost.exe.bak is not Boost's to delete.</summary>
        private bool IsOurs(string file)
        {
            return file.Equals(Fresh, StringComparison.OrdinalIgnoreCase) || Regex.IsMatch(file.Substring(exe.Length), @"^\.\d{18,19}\.old$");
        }

        /// <summary>The new version is started before the old one has gone, and there may only be one.</summary>
        internal static void WaitForOld(string[] args)
        {
            int at = Array.IndexOf(args, "--updated"), pid;
            if (at < 0 || at + 1 >= args.Length || !int.TryParse(args[at + 1], out pid)) return;
            try { using (Process old = Process.GetProcessById(pid)) old.WaitForExit(20000); }
            catch (ArgumentException) { }           // gone already
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
        }

        // MARK: The only connection Boost makes

        /// <summary>Reads an address, and no more of it than it should have.</summary>
        internal static byte[] Get(string url, int most)
        {
            if (!Release.Safe(url)) throw new FormatException("not a safe address");
            // Left to itself, a program for .NET 4 still offers versions of this that were given up long ago.
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            var request = (HttpWebRequest)WebRequest.Create(url);
            request.UserAgent = "Boost/" + Program.Version + " (Windows)";
            request.Timeout = request.ReadWriteTimeout = 20000;
            using (var answer = (HttpWebResponse)request.GetResponse())
            using (Stream from = answer.GetResponseStream())
            {
                if (!Release.Safe(answer.ResponseUri.ToString())) throw new FormatException("sent on to an unsafe address");
                var all = new MemoryStream();
                var part = new byte[81920];
                int n;
                while ((n = from.Read(part, 0, part.Length)) > 0)
                {
                    all.Write(part, 0, n);
                    if (all.Length > most) throw new FormatException("longer than it should be");
                }
                return all.ToArray();
            }
        }
    }
}
