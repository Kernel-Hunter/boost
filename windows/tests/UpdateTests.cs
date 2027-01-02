using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Boost
{
    /// <summary>
    /// An update replaces the program itself, so most of these are about what must not be
    /// installed. They run against a server on this PC and a key made for the occasion.
    /// </summary>
    public static class UpdateTests
    {
        private static readonly DateTime Now = new DateTime(2026, 1, 1, 12, 0, 0, DateTimeKind.Utc);
        private static byte[] Hex(string s) { return Enumerable.Range(0, s.Length / 2).Select(i => Convert.ToByte(s.Substring(2 * i, 2), 16)).ToArray(); }

        // MARK: The signature

        /// <summary>Only the tests sign. The real key never leaves the maintainer's Mac.</summary>
        private sealed class Signer
        {
            private readonly BigInteger secret;
            private readonly byte[] prefix;
            public readonly byte[] Public;
            public Signer(byte[] seed)
            {
                byte[] h;
                using (var sha = new SHA512CryptoServiceProvider()) h = sha.ComputeHash(seed);
                prefix = h.Skip(32).ToArray();
                byte[] low = h.Take(32).ToArray();
                low[0] &= 248; low[31] &= 127; low[31] |= 64;
                secret = Ed25519.Number(low);
                Public = Ed25519.Encode(Ed25519.Times(secret, Ed25519.Base));
            }
            public byte[] Sign(byte[] message)
            {
                BigInteger r = Ed25519.Hash(prefix, message) % Ed25519.Order;
                byte[] first = Ed25519.Encode(Ed25519.Times(r, Ed25519.Base));
                BigInteger k = Ed25519.Hash(first.Concat(Public).ToArray(), message) % Ed25519.Order;
                return first.Concat(Ed25519.Bytes((r + k * secret) % Ed25519.Order)).ToArray();
            }
        }

        /// <summary>Secret, public, message and signature, from section 7.1 of RFC 8032.</summary>
        private static readonly string[][] Standard = {
            new[] { "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60", "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a", "", "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b" },
            new[] { "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb", "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c", "72", "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00" },
            new[] { "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7", "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025", "af82", "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a" },
        };

        [Test("The signature check agrees with the examples in the standard")]
        static void Examples()
        {
            foreach (string[] e in Standard)
            {
                Check.True(Ed25519.Verify(Hex(e[3]), Hex(e[2]), Hex(e[1])), "refused a good one");
                // The signing in these tests is only worth something if it is right too.
                var s = new Signer(Hex(e[0]));
                Check.Same(Hex(e[1]), s.Public);
                Check.Same(Hex(e[3]), s.Sign(Hex(e[2])));
            }
        }

        [Test("A signature with anything changed about it is refused")]
        static void Tampered()
        {
            byte[] key = Hex(Standard[2][1]), message = Hex(Standard[2][2]), good = Hex(Standard[2][3]);
            for (int i = 0; i < 64; i++) { byte[] s = (byte[])good.Clone(); s[i] ^= 1; Check.True(!Ed25519.Verify(s, message, key), "byte " + i + " of the signature"); }
            Check.True(!Ed25519.Verify(good, Hex("af83"), key), "another message");
            Check.True(!Ed25519.Verify(good, message, Hex(Standard[1][1])), "another key");
            Check.True(!Ed25519.Verify(good.Take(63).ToArray(), message, key) && !Ed25519.Verify(new byte[0], message, key), "too short");
            // Adding the order gives another number with the same meaning.
            byte[] again = good.Take(32).Concat(Ed25519.Bytes(Ed25519.Number(good.Skip(32).ToArray()) + Ed25519.Order)).ToArray();
            Check.True(!Ed25519.Verify(again, message, key), "a second spelling");
        }

        [Test("The built-in key is the one the Mac app trusts")]
        static void SameKey()
        {
            Check.Equal(32, Convert.FromBase64String(Updates.Key).Length);
            Check.True(Ed25519.Decode(Convert.FromBase64String(Updates.Key)) != null, "not a key");
            string mac = Path.Combine(Path.GetDirectoryName(Program.Self), @"..\..\Scripts\build.sh");
            if (!File.Exists(mac)) { Console.WriteLine("        (the Mac's build.sh is not here, so not compared)"); return; }
            Check.True(File.ReadAllText(mac).Contains(Updates.Key), "Scripts/build.sh has another key");
        }

        [Test("A real update of the Mac app passes the check with the real key")]
        static void RealSignature()
        {
            // 11 MB, so only where somebody asked for it. GitHub's machine does.
            if (Environment.GetEnvironmentVariable("BOOST_NETWORK") != "1") { Console.WriteLine("        (left out, BOOST_NETWORK is not 1)"); return; }
            Match newest;
            byte[] zip;
            try
            {
                newest = Regex.Match(Encoding.UTF8.GetString(Updates.Get("https://kernel-hunter.github.io/boost/appcast.xml", 1000000)), "<enclosure[^>]*>");
                zip = Updates.Get(Regex.Match(newest.Value, "url=\"([^\"]+)\"").Groups[1].Value, Release.Most);
            }
            catch (WebException e) { Console.WriteLine("        (left out, no connection: " + e.Message + ")"); return; }
            byte[] signature = Convert.FromBase64String(Regex.Match(newest.Value, "edSignature=\"([^\"]+)\"").Groups[1].Value), key = Convert.FromBase64String(Updates.Key);
            Check.True(Ed25519.Verify(signature, zip, key), "refused a real one");
            zip[zip.Length / 2] ^= 1;
            Check.True(!Ed25519.Verify(signature, zip, key), "took a changed one");
            Console.WriteLine("        (checked " + zip.Length + " bytes)");
        }

        // MARK: The feed

        private const string Good = "# a comment\r\nversion=1.2.3\nurl=https://example.com/Boost.exe\nnotes=https://example.com/notes?a=b\nlength=1000\nsignature=AAAA\n";
        private static bool Reads(string feed) { try { Release.Read(feed); return true; } catch (FormatException) { return false; } }

        [Test("The feed is read, and one without a release means nothing new")]
        static void Feed()
        {
            Release r = Release.Read(Good);
            Check.Equal(new Version(1, 2, 3), r.Version);
            Check.Equal("https://example.com/notes?a=b", r.Notes);
            Check.Equal(1000, r.Length);
            Check.True(Release.Read("# nothing yet\nversion=none\n") == null, "none");
        }

        [Test("What is not a feed is an error and never \"nothing new\"")]
        static void NotAFeed()
        {
            foreach (string bad in new[] { "", "# only a comment", "<html><body>Please sign in</body></html>", "<a href=\"x\">sign in</a>", Good.Replace("1.2.3", "1.2"), Good.Replace("1.2.3", "1.2.3-beta"), Good.Replace("1.2.3", "99999999999.1.1"),
                Good.Replace("length=1000", "length=-1"), Good.Replace("length=1000", "length=999999999"), Good.Replace("signature=AAAA", ""), Good.Replace("AAAA", "?"), Good.Replace("url=https", "url=http"), Good.Replace("notes=https", "notes=file") })
                Check.True(!Reads(bad), "took: " + bad);
        }

        [Test("The feed in this repository can be read")]
        static void OwnFeed()
        {
            string file = Path.Combine(Path.GetDirectoryName(Program.Self), @"..\..\docs\windows-update.txt");
            Check.True(File.Exists(file), "docs/windows-update.txt is missing");
            Release r = Release.Read(File.ReadAllText(file));
            Check.True(r == null || r.Signature.Length == 64, "not a signature");
        }

        // MARK: When

        [Test("Boost looks at once, then every five minutes, whatever the clock does")]
        static void Due()
        {
            Check.True(UpdateRules.IsDue(null, Now), "never looked");
            Check.True(!UpdateRules.IsDue(Now.AddSeconds(-299), Now), "too soon");
            Check.True(UpdateRules.IsDue(Now.AddSeconds(-300), Now), "five minutes");
            Check.True(UpdateRules.IsDue(Now.AddDays(1), Now), "the clock was set back");
            Check.True(!UpdateRules.TriesAgain(Now.AddMinutes(-30), Now) && UpdateRules.TriesAgain(Now.AddMinutes(-61), Now), "a refused one, once an hour");
        }

        [Test("It installs by itself only when nobody is using Boost and nothing is going on")]
        static void Quiet()
        {
            Check.True(UpdateRules.InstallsNow(true, true, false, false), "quiet");
            Check.True(!UpdateRules.InstallsNow(false, true, false, false), "nothing to install");
            Check.True(!UpdateRules.InstallsNow(true, false, false, false), "turned off");
            Check.True(!UpdateRules.InstallsNow(true, true, true, false), "in use");
            Check.True(!UpdateRules.InstallsNow(true, true, false, true), "busy");
            Check.True(UpdateRules.Notifies(false, false) && !UpdateRules.Notifies(true, false) && !UpdateRules.Notifies(false, true), "only when nobody sees the card and it does not install soon");
        }

        // MARK: From start to finish

        /// <summary>A Boost of its own in a folder of its own, and a server that offers it an update.</summary>
        private sealed class Rig : IDisposable
        {
            public readonly string Folder = Path.Combine(Disk.Resolve(Program.Data), "update-" + Guid.NewGuid().ToString("N")), Exe;
            public readonly Dictionary<string, byte[]> Pages = new Dictionary<string, byte[]>();
            public readonly List<string> Asked = new List<string>(), Told = new List<string>();
            public readonly Signer Signer = new Signer(Guid.NewGuid().ToByteArray().Concat(Guid.NewGuid().ToByteArray()).ToArray());
            public readonly Engine Engine;
            public readonly Updates Updates;
            public bool Left;
            private readonly TcpListener server = new TcpListener(IPAddress.Loopback, 0);
            private readonly string address;

            public Rig(string current)
            {
                Directory.CreateDirectory(Folder);
                Exe = Path.Combine(Folder, "Boost.exe");
                File.WriteAllText(Exe, "the old one");
                server.Start();
                address = "http://127.0.0.1:" + ((IPEndPoint)server.LocalEndpoint).Port;
                new Thread(Serve) { IsBackground = true }.Start();
                Engine = new Engine { IsActive = () => false };
                foreach (string s in new[] { "updateChecks", "updateInstalls" }) Engine.Settings.Set(s, true);
                foreach (string s in new[] { "lastVersion", "updatedAt" }) Engine.Settings.Set(s, "");
                Engine.Alert += (title, text, where) => { Told.Add(title); Check.Equal("updates", where); };
                Updates = new Updates(Engine, Exe, address + "/feed", Convert.ToBase64String(Signer.Public), new Version(current)) { Leave = () => Left = true, InUse = () => false };
            }
            private void Serve()
            {
                while (true)
                    try
                    {
                        using (TcpClient c = server.AcceptTcpClient())
                        using (NetworkStream s = c.GetStream())
                        {
                            var r = new StreamReader(s);
                            string first = r.ReadLine(), line;
                            while (!string.IsNullOrEmpty(line = r.ReadLine())) lock (Asked) Asked.Add(line);
                            byte[] page;
                            bool there = Pages.TryGetValue((first ?? "GET /").Split(' ')[1], out page);
                            byte[] head = Encoding.ASCII.GetBytes("HTTP/1.1 " + (there ? "200 OK" : "404 Not Found") + "\r\nConnection: close\r\nContent-Length: " + (there ? page.Length : 0) + "\r\n\r\n");
                            s.Write(head, 0, head.Length);
                            if (there) s.Write(page, 0, page.Length);
                        }
                    }
                    catch (IOException) { }                     // it hung up, having read enough
                    catch (SocketException) { return; }
                    catch (InvalidOperationException) { return; }
            }
            public void Offer(byte[] program, string version, byte[] signature = null, int? length = null)
            {
                Pages["/Boost.exe"] = program;
                Pages["/feed"] = Encoding.UTF8.GetBytes("version=" + version + "\nurl=" + address + "/Boost.exe\nnotes=" + address + "/notes\nlength=" + (length ?? program.Length) + "\nsignature=" + Convert.ToBase64String(signature ?? Signer.Sign(program)) + "\n");
            }
            public string Status { get { return Updates.Status(DateTime.UtcNow); } }
            /// <summary>Presses Check Now and waits for whatever comes of it.</summary>
            public string Look()
            {
                Updates.Check(true);
                Check.True(UiTests.Pump(() => !Updates.Checking && Updates.News != News.Downloading, 20), "took too long");
                return Status;
            }
            /// <summary>Waits for a look it takes by itself. Not by the time of the last one: a look here
            /// is over before the clock of some versions of Windows goes on.</summary>
            public bool LooksAgain()
            {
                return UiTests.Pump(() => { lock (Asked) return Asked.Count > 0 && !Updates.Checking; }, 10);
            }
            public string[] Files { get { return Directory.GetFiles(Folder).Select(Path.GetFileName).OrderBy(f => f, StringComparer.Ordinal).ToArray(); } }
            public string Old { get { return Files.Single(f => f.EndsWith(".old")); } }
            public void Dispose() { server.Stop(); }
        }
        /// <summary>The new version in these tests is a copy of this program, and only says how it was started.</summary>
        public static int Started(string[] args) { File.WriteAllText(Program.Self + ".started", string.Join(" ", args)); return 0; }

        /// <summary>This program says which version of Boost it is, because the whole app is compiled into it.</summary>
        private static readonly byte[] Real = File.ReadAllBytes(Program.Self);
        private static byte[] Changed { get { var c = (byte[])Real.Clone(); c[c.Length / 2] ^= 1; return c; } }

        private static void With(Action<Rig> test, string current = "0.0.9") { UiTests.Sta(() => { using (var r = new Rig(current)) test(r); }); }

        [Test("A new version is fetched, checked, put in place and started, and the old one goes")]
        static void StartToFinish()
        {
            With(r =>
            {
                r.Offer(Real, Program.Version);
                Check.Equal("Boost " + Program.Version + " is ready to install", r.Look());
                Check.Equal(News.Ready, r.Updates.News);
                Check.Same(new[] { "Boost.exe", "Boost.exe.new" }, r.Files);
                Check.Equal("the old one", File.ReadAllText(r.Exe));
                // It would install at the next minute, so nobody needs to be told.
                Check.Equal(0, r.Told.Count);
                r.Updates.InstallIfQuiet();
                Check.True(r.Left, "the old one stays open");
                Check.True(File.ReadAllBytes(r.Exe).SequenceEqual(Real), "not in place");
                string how = "--updated " + Process.GetCurrentProcess().Id + " --background";
                Check.True(LiveTests.Until(() => { try { return File.ReadAllText(r.Exe + ".started") == how; } catch (IOException) { return false; } }), "not started, or differently");
                Check.Equal("the old one", File.ReadAllText(Path.Combine(r.Folder, r.Old)));
                r.Updates.InstallAtExit();
                Check.Equal(3, r.Files.Length);

                // And what the new one does when it starts.
                File.WriteAllText(r.Exe + ".config", "mine"); File.WriteAllText(r.Exe + ".bak", "mine"); File.WriteAllText(r.Exe + ".2.old", "mine");
                r.Updates.Tidy();
                Check.Same(new[] { "Boost.exe", "Boost.exe.2.old", "Boost.exe.bak", "Boost.exe.config", "Boost.exe.started" }, r.Files);
            });
        }

        [Test("The request says which version asks, and nothing about the PC or its user")]
        static void Private()
        {
            With(r =>
            {
                r.Pages["/feed"] = Encoding.UTF8.GetBytes("version=none");
                Check.True(r.Look().StartsWith("Boost is up to date."), r.Status);
                Check.Same(new[] { "Connection", "Host", "User-Agent" }, r.Asked.Select(h => h.Split(':')[0]).OrderBy(h => h));
                Check.True(r.Asked.Contains("User-Agent: Boost/" + Program.Version + " (Windows)"), "says something else");
            });
        }

        [Test("What the maker did not sign is not kept, not installed and not fetched again at once")]
        static void Refused()
        {
            With(r =>
            {
                r.Offer(Changed, Program.Version, r.Signer.Sign(Real));
                Check.True(r.Look().Contains("was refused"), "changed: " + r.Status);
                r.Offer(Real, Program.Version, new Signer(new byte[32]).Sign(Real));
                Check.True(r.Look().Contains("was refused"), "another key: " + r.Status);
                r.Offer(Real, Program.Version, null, Real.Length + 1);
                Check.True(r.Look().Contains("was refused"), "another size: " + r.Status);
                r.Offer(Real, Program.Version, null, 1000);
                Check.True(r.Look().Contains("was refused"), "more than it said: " + r.Status);
                Check.Same(new[] { "Boost.exe" }, r.Files);
                r.Updates.InstallIfQuiet();
                r.Updates.InstallAtExit();
                r.Updates.RestartNow();
                Check.Equal("the old one", File.ReadAllText(r.Exe));
                Check.True(!r.Left, "left");
                // Looks again by itself, and does not fetch it.
                r.Asked.Clear();
                r.Updates.Start();
                r.Updates.Looks = true;
                Check.True(r.LooksAgain(), "did not look");
                UiTests.Pump(() => false, 0.5);
                Check.Equal(1, r.Asked.Count(h => h.StartsWith("Host")));
            });
        }

        [Test("An old version, signed as it once was, is not taken for a new one")]
        static void Replayed()
        {
            // Whoever can write the feed but not sign could bring an old fault back.
            With(r =>
            {
                r.Offer(Real, "9.0.0");
                Check.True(r.Look().Contains("was refused"), r.Status);
                Check.Same(new[] { "Boost.exe" }, r.Files);
            });
            foreach (string current in new[] { Program.Version, "99.0.0" })
                With(r =>
                {
                    r.Offer(Real, Program.Version);
                    Check.True(r.Look().StartsWith("Boost is up to date."), current + ": " + r.Status);
                    Check.Same(new[] { "Boost.exe" }, r.Files);
                }, current);
        }

        [Test("A download that somebody changed or took from the disk is not installed")]
        static void ChangedLater()
        {
            With(r =>
            {
                r.Offer(Real, Program.Version);
                r.Look();
                File.WriteAllBytes(r.Exe + ".new", Changed);
                r.Updates.RestartNow();
                Check.True(!r.Left && !r.Updates.IsReady, "installed");
                Check.True(r.Status.Contains("was changed"), r.Status);
                Check.Same(new[] { "Boost.exe" }, r.Files);
                Check.Equal("Boost " + Program.Version + " is ready to install", r.Look());
                File.Delete(r.Exe + ".new");
                r.Updates.RestartNow();
                Check.True(!r.Left && r.Status.Contains("is gone"), r.Status);
                Check.Equal("the old one", File.ReadAllText(r.Exe));
            });
        }

        [Test("When Windows does not start the new version, the old one stays where it was")]
        static void PutBack()
        {
            With(r =>
            {
                // For a processor that this PC does not have.
                var foreign = (byte[])Real.Clone();
                int at = BitConverter.ToInt32(foreign, 0x3C) + 4;
                foreign[at] = 0x66; foreign[at + 1] = 0x01;
                r.Offer(foreign, Program.Version);
                Check.Equal("Boost " + Program.Version + " is ready to install", r.Look());
                r.Updates.RestartNow();
                Check.True(!r.Left, "left without a new one");
                Check.Equal("the old one", File.ReadAllText(r.Exe));
                Check.True(r.Status.Contains("did not start"), r.Status);
                r.Updates.InstallAtExit();
                Check.Equal("the old one", File.ReadAllText(r.Exe));
            });
        }

        [Test("A program that is running can be replaced, and one held open is left as it is")]
        static void WhileRunning()
        {
            With(r =>
            {
                File.Copy(Program.Self, r.Exe, true);
                Process running = LiveTests.Start(r.Exe, "--sleep");
                try
                {
                    r.Offer(Real, Program.Version);
                    r.Look();
                    using (new FileStream(r.Exe + ".new", FileMode.Open, FileAccess.Read, FileShare.Read))
                    {
                        r.Updates.RestartNow();
                        Check.True(!r.Left && r.Updates.IsReady, "left");
                        Check.True(r.Status.Contains("could not be put in place"), r.Status);
                        Check.Same(new[] { "Boost.exe", "Boost.exe.new" }, r.Files);
                    }
                    r.Updates.RestartNow();
                    Check.True(r.Left && !running.HasExited, "did not work beside a running one");
                    r.Updates.Tidy();
                    Check.True(r.Old != null, "took one that is running");
                }
                finally { running.Kill(); running.WaitForExit(); }
                Check.True(LiveTests.Until(() => { r.Updates.Tidy(); return !r.Files.Any(f => f.EndsWith(".old")); }), "the old one is never cleared away");
            });
        }

        [Test("A look that ends during a download does not leave a version ready that nobody knows")]
        static void Overlap()
        {
            With(r =>
            {
                r.Updates.Installs = false;
                r.Offer(Real, Program.Version);
                r.Look();
                Check.Equal(News.Available, r.Updates.News);
                // The feed takes it back just as somebody presses Update.
                r.Pages["/feed"] = Encoding.UTF8.GetBytes("version=none");
                r.Updates.Check(true);
                r.Updates.Fetch(true);
                UiTests.Pump(() => false, 4);
                Check.True(!r.Updates.Checking && r.Updates.News != News.Downloading, "took too long");
                Check.Equal(r.Updates.IsAvailable, r.Updates.IsReady);
                r.Updates.RestartNow();
                Check.Equal(r.Left ? 0 : 1, File.ReadAllText(r.Exe) == "the old one" ? 1 : 0);
            });
        }

        [Test("Nobody is interrupted: a window, a setting and a shutdown each hold it back")]
        static void HeldBack()
        {
            With(r =>
            {
                r.Updates.InUse = () => true;
                r.Offer(Real, Program.Version);
                r.Look();
                Check.Same(new[] { "Boost " + Program.Version + " is ready" }, r.Told);
                r.Updates.InstallIfQuiet();
                Check.True(!r.Left, "with a window open");
                r.Updates.InUse = () => false;
                r.Updates.Installs = false;
                r.Updates.InstallIfQuiet();
                r.Updates.InstallAtExit();
                r.Updates.Installs = true;
                r.Updates.Ending = true;
                r.Updates.InstallIfQuiet();
                r.Updates.InstallAtExit();
                Check.True(!r.Left, "turned off, or while Windows ends");
                Check.Equal("the old one", File.ReadAllText(r.Exe));
                r.Updates.Ending = false;
                r.Updates.InstallAtExit();
                Check.True(File.ReadAllBytes(r.Exe).SequenceEqual(Real), "not installed on the way out");
                Check.True(!File.Exists(r.Exe + ".started"), "started although somebody quit");
            });
        }

        [Test("With installing turned off it only says so, and Update does the rest")]
        static void OnlyTold()
        {
            With(r =>
            {
                r.Updates.Installs = false;
                r.Offer(Real, Program.Version);
                Check.Equal("Boost " + Program.Version + " is available", r.Look());
                Check.Equal(News.Available, r.Updates.News);
                Check.Same(new[] { "Boost.exe" }, r.Files);
                Check.Same(new[] { "Boost " + Program.Version + " is available" }, r.Told);
                r.Updates.Later();
                Check.Equal(News.None, r.Updates.News);
                r.Updates.Fetch(true);
                Check.True(UiTests.Pump(() => r.Updates.IsReady, 20), "not fetched");
                Check.Equal(News.Ready, r.Updates.News);
                r.Updates.InstallAtExit();
                Check.True(File.ReadAllBytes(r.Exe).SequenceEqual(Real), "asked for, but not installed on the way out");
            });
        }

        [Test("A version put off in the window is not brought up again by Windows")]
        static void PutOff()
        {
            With(r =>
            {
                r.Updates.Installs = false;
                r.Engine.IsActive = () => true;
                r.Offer(Real, Program.Version);
                r.Look();
                r.Updates.Later();
                r.Engine.IsActive = () => false;
                r.Updates.Start();
                r.Asked.Clear();
                r.Updates.Looks = true;
                Check.True(r.LooksAgain(), "did not look");
                Check.Equal(0, r.Told.Count);
                Check.Equal(News.None, r.Updates.News);
            });
        }

        [Test("Turned off, it asks nobody anything")]
        static void Off()
        {
            With(r =>
            {
                r.Updates.Looks = false;
                r.Offer(Real, Program.Version);
                r.Updates.Start();
                r.Updates.LookIfDue();
                UiTests.Pump(() => false, 0.5);
                Check.Equal(0, r.Asked.Count);
                Check.Equal("Not checked yet", r.Status);
                Check.True(!r.Updates.Installs, "still installs");
                r.Updates.Looks = true;
                Check.True(UiTests.Pump(() => r.Updates.IsReady, 20), "does not look when turned on again");
            });
        }

        [Test("A server that is gone or talks nonsense is said, and does no harm")]
        static void NoServer()
        {
            With(r =>
            {
                Check.Equal("The update server answered with error 404.", r.Look());
                r.Pages["/feed"] = Encoding.UTF8.GetBytes("<html>Please sign in</html>");
                Check.Equal("The answer of the update server could not be read.", r.Look());
                r.Offer(Real, Program.Version);
                r.Pages.Remove("/Boost.exe");
                Check.Equal("Boost " + Program.Version + " could not be downloaded.", r.Look());
                r.Offer(Real, Program.Version);
                Check.Equal("Boost " + Program.Version + " is ready to install", r.Look());
                r.Pages.Clear();
                r.Look();
                Check.True(r.Updates.IsReady, "forgot what it had");
                r.Dispose();
                Check.Equal("The update server could not be reached.", r.Look());
            });
        }

        [Test("The first start is not an update, and the start after one says so")]
        static void AfterOne()
        {
            With(r =>
            {
                r.Pages["/feed"] = Encoding.UTF8.GetBytes("version=none");
                r.Updates.Start();
                Check.Equal(News.None, r.Updates.News);
                Check.Equal("0.0.9", r.Engine.Settings.Get("lastVersion", ""));
                Check.True(UiTests.Pump(() => r.Updates.Checked != null, 10), "does not look when it starts");
                Check.True(r.Status.StartsWith("Boost is up to date."), r.Status);
                r.Engine.Settings.Set("lastVersion", "0.0.8");
                r.Updates.Start();
                Check.Equal(News.Updated, r.Updates.News);
                Check.Equal(new Version(0, 0, 9), r.Updates.Newest);
                Check.True(r.Look().StartsWith("Updated "), r.Status);
            });
        }

        [Test("The new version waits for the old one to end, but not for a number that is gone")]
        static void Waits()
        {
            Process p = LiveTests.Start(Program.Self, "--updated");
            Updates.WaitForOld(new[] { "--updated", p.Id.ToString(), "--background" });
            Check.True(p.HasExited, "did not wait");
            foreach (string[] args in new[] { new[] { "--updated", p.Id.ToString() }, new[] { "--updated" }, new[] { "--updated", "x" }, new string[0] }) Updates.WaitForOld(args);
        }
    }
}
