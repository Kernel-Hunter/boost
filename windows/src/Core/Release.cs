using System;
using System.Collections.Generic;
using System.Linq;
using System.Numerics;
using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace Boost
{
    /// <summary>The newest version, as the feed names it. windows/offer.sh writes the feed.</summary>
    public sealed class Release
    {
        public Version Version;
        public string Url, Notes;
        public int Length;
        public byte[] Signature;

        /// <summary>
        /// Lines of key=value. Null when it says that there is no release yet, and an
        /// error for anything else: the sign-in page of a hotel must not be read as
        /// "nothing new".
        /// </summary>
        public static Release Read(string feed)
        {
            var said = new Dictionary<string, string>();
            foreach (string line in feed.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0 && l[0] != '#'))
            {
                int i = line.IndexOf('=');
                if (i < 1) throw new FormatException("not a line of a feed");
                said[line.Substring(0, i)] = line.Substring(i + 1);
            }
            string version;
            if (!said.TryGetValue("version", out version)) throw new FormatException("no version");
            if (version == "none") return null;
            if (!Regex.IsMatch(version, @"^\d{1,5}\.\d{1,5}\.\d{1,5}$")) throw new FormatException("not a version");
            string url, notes, length, signature;
            if (!said.TryGetValue("url", out url) || !said.TryGetValue("notes", out notes) || !said.TryGetValue("length", out length) || !said.TryGetValue("signature", out signature)) throw new FormatException("something is missing");
            var r = new Release { Version = new Version(version), Url = url, Notes = notes, Signature = Convert.FromBase64String(signature) };
            if (!Safe(url) || !Safe(notes)) throw new FormatException("not a safe address");
            if (!int.TryParse(length, out r.Length) || r.Length < 1 || r.Length > Most) throw new FormatException("not a size");
            return r;
        }
        /// <summary>Boost is under 1 MB. Nobody can make it fill the memory with a "new version".</summary>
        public const int Most = 50000000;

        /// <summary>Only over a connection that nobody can read or change. This PC itself is for the tests.</summary>
        public static bool Safe(string url)
        {
            Uri u;
            return Uri.TryCreate(url, UriKind.Absolute, out u) && (u.Scheme == Uri.UriSchemeHttps || (u.Scheme == Uri.UriSchemeHttp && u.IsLoopback));
        }
    }

    /// <summary>When to look, when to install and what to say, as on the Mac.</summary>
    public static class UpdateRules
    {
        /// <summary>Every five minutes. A clock set back must not stop it until it catches up.</summary>
        public static bool IsDue(DateTime? last, DateTime now) { return last == null || Math.Abs((now - last.Value).TotalSeconds) >= 300; }
        /// <summary>One that could not be used is not fetched again every five minutes.</summary>
        public static bool TriesAgain(DateTime? failed, DateTime now) { return failed == null || Math.Abs((now - failed.Value).TotalSeconds) >= 3600; }
        /// <summary>Never while Boost is being looked at or is in the middle of something.</summary>
        public static bool InstallsNow(bool ready, bool byItself, bool inUse, bool busy) { return ready && byItself && !inUse && !busy; }
        /// <summary>The card is in the window. With another program in front, Windows says it.</summary>
        public static bool Notifies(bool inFront, bool installsSoon) { return !inFront && !installsSoon; }
    }

    /// <summary>
    /// Ed25519 (RFC 8032), checking only. .NET Framework has no such call, and the key
    /// that signs Boost's updates is of this kind. Everything here is public, so it does
    /// not matter that the time it takes depends on the numbers.
    /// </summary>
    public static class Ed25519
    {
        private static readonly BigInteger P = BigInteger.Pow(2, 255) - 19;
        internal static readonly BigInteger Order = BigInteger.Pow(2, 252) + BigInteger.Parse("27742317777372353535851937790883648493");
        private static readonly BigInteger D = Mod(-121665 * Invert(121666)), RootOfMinusOne = BigInteger.ModPow(2, (P - 1) / 4, P);
        internal static readonly Point Base = Decode(Bytes(Mod(4 * Invert(5))));

        /// <summary>A point as four numbers, which adds without dividing.</summary>
        internal sealed class Point { public BigInteger X, Y, Z, T; }

        public static bool Verify(byte[] signature, byte[] message, byte[] key)
        {
            if (signature.Length != 64 || key.Length != 32) return false;
            Point a = Decode(key), r = Decode(signature.Take(32).ToArray());
            BigInteger s = Number(signature.Skip(32).ToArray());
            // A larger one would be a second spelling of the same signature.
            if (a == null || r == null || s >= Order) return false;
            BigInteger h = Hash(signature.Take(32).Concat(key).ToArray(), message) % Order;
            return Encode(Times(s, Base)).SequenceEqual(Encode(Add(r, Times(h, a))));
        }

        internal static BigInteger Hash(byte[] first, byte[] then)
        {
            // Not SHA512.Create(), which refuses to work on PCs that allow certified code only.
            using (var sha = new SHA512CryptoServiceProvider())
            {
                sha.TransformBlock(first, 0, first.Length, null, 0);
                sha.TransformFinalBlock(then, 0, then.Length);
                return Number(sha.Hash);
            }
        }

        /// <summary>The lowest byte comes first. The zero at the end keeps it from being read as negative.</summary>
        internal static BigInteger Number(byte[] bytes) { return new BigInteger(bytes.Concat(new byte[] { 0 }).ToArray()); }
        internal static byte[] Bytes(BigInteger n) { var all = new byte[32]; byte[] some = n.ToByteArray(); Array.Copy(some, all, Math.Min(32, some.Length)); return all; }
        private static BigInteger Mod(BigInteger n) { n %= P; return n.Sign < 0 ? n + P : n; }
        private static BigInteger Invert(BigInteger n) { return BigInteger.ModPow(n, P - 2, P); }

        internal static Point Add(Point p, Point q)
        {
            BigInteger a = Mod((p.Y - p.X) * (q.Y - q.X)), b = Mod((p.Y + p.X) * (q.Y + q.X)), c = Mod(2 * p.T * q.T % P * D), d = Mod(2 * p.Z * q.Z);
            BigInteger e = b - a, f = d - c, g = d + c, h = b + a;
            return new Point { X = Mod(e * f), Y = Mod(g * h), Z = Mod(f * g), T = Mod(e * h) };
        }

        internal static Point Times(BigInteger n, Point p)
        {
            var sum = new Point { X = 0, Y = 1, Z = 1, T = 0 };
            for (; n > 0; n >>= 1) { if (!n.IsEven) sum = Add(sum, p); p = Add(p, p); }
            return sum;
        }

        internal static byte[] Encode(Point p)
        {
            BigInteger z = Invert(p.Z), x = Mod(p.X * z);
            byte[] all = Bytes(Mod(p.Y * z));
            if (!x.IsEven) all[31] |= 0x80;
            return all;
        }

        /// <summary>Null when these bytes are no point of the curve.</summary>
        internal static Point Decode(byte[] bytes)
        {
            byte[] low = (byte[])bytes.Clone();
            low[31] &= 0x7F;
            BigInteger y = Number(low);
            if (y >= P) return null;
            BigInteger square = Mod((y * y - 1) * Invert(Mod(D * y * y + 1)));
            BigInteger x = BigInteger.ModPow(square, (P + 3) / 8, P);
            if (Mod(x * x - square) != 0) x = Mod(x * RootOfMinusOne);
            if (Mod(x * x - square) != 0) return null;
            bool odd = (bytes[31] & 0x80) != 0;
            if (x.IsZero && odd) return null;
            if (x.IsEven == odd) x = P - x;
            return new Point { X = x, Y = y, Z = 1, T = Mod(x * y) };
        }
    }
}
