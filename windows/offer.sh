#!/bin/bash
# Offers a published Windows release to everyone who has Boost for Windows.
# Usage: bash windows/offer.sh <version>        e.g. bash windows/offer.sh 0.2.0
#
# Scripts/appcast.sh for Windows. Run it on the Mac that has the signing key, after
# windows-release.yml has published windows-v<version>. It downloads that Boost.exe,
# checks it against the SHA-256 in the release notes, signs it with the key in your login
# Keychain, writes docs/windows-update.txt and commits it. Pushing that commit is what
# makes installed copies see the update.
#
# Needs curl, python3 and Sparkle's sign_update, as Scripts/appcast.sh does. SPARKLE_BIN
# and SPARKLE_KEY_FILE mean the same as there.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 1; }

VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "usage: bash windows/offer.sh <version>   (for example 0.2.0)"

REPO="Kernel-Hunter/boost"
TAG="windows-v$VERSION"
FEED="docs/windows-update.txt"
EXE_URL="https://github.com/$REPO/releases/download/$TAG/Boost.exe"
SPARKLE_BIN="${SPARKLE_BIN:-.build/artifacts/sparkle/Sparkle/bin}"
[ -x "$SPARKLE_BIN/sign_update" ] || fail "sign_update not found in $SPARKLE_BIN. Run 'swift build' once, or set SPARKLE_BIN."

# The feed goes into a commit, so nothing half-edited may be in it.
if ! git diff --quiet -- "$FEED" || ! git diff --cached --quiet -- "$FEED"; then
  fail "$FEED has uncommitted changes. Commit or discard them first."
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "reading release ${TAG}..."
curl -fsSL "https://api.github.com/repos/$REPO/releases/tags/$TAG" -o "$WORK/release.json" \
  || fail "No published release $TAG on GitHub yet."
EXPECTED="$(python3 -I - "$WORK/release.json" <<'PY'
import json, re, sys
match = re.search(r"SHA-256:\s*`([0-9a-f]{64})`", json.load(open(sys.argv[1], encoding="utf-8")).get("body") or "")
print(match.group(1) if match else "")
PY
)"
[ -n "$EXPECTED" ] || fail "The notes for $TAG have no SHA-256 line. Was it published by windows-release.yml?"

echo "downloading Boost.exe..."
curl -fsSL "$EXE_URL" -o "$WORK/Boost.exe"
ACTUAL="$(shasum -a 256 "$WORK/Boost.exe" | cut -d' ' -f1)"
[ "$ACTUAL" = "$EXPECTED" ] || fail "Checksum mismatch for $EXE_URL: the release notes say $EXPECTED, the download is $ACTUAL."
echo "  SHA-256 matches the release notes"

# Two mistakes that would only show on users' PCs: another version than the tag, which
# Boost refuses, and a build with another public key, which would refuse the next update.
KEY="$(sed -n 's/.*const string Key = "\([^"]*\)".*/\1/p' windows/src/App/Updates.cs)"
python3 -I - "$WORK/Boost.exe" "$VERSION" "$KEY" <<'PY'
import re, sys
exe = open(sys.argv[1], "rb").read()
wide = lambda text: text.encode("utf-16-le")
if not re.search(re.escape(wide("ProductVersion")) + b"\0+" + re.escape(wide(sys.argv[2] + ".0")) + b"\0\0", exe):
    sys.exit(f"The Boost.exe in the release does not say that it is {sys.argv[2]}.")
if not sys.argv[3] or wide(sys.argv[3]) not in exe:
    sys.exit("The Boost.exe in the release does not carry the public key in windows/src/App/Updates.cs.")
PY
if [ -n "${SPARKLE_KEY_FILE:-}" ]; then
  KEY_ARGS=(--ed-key-file "$SPARKLE_KEY_FILE")
  echo "  signing with $SPARKLE_KEY_FILE; not checked against the app's key ($KEY)"
else
  KEY_ARGS=()
  OUR_KEY="$("$SPARKLE_BIN/generate_keys" -p)"
  [ "$KEY" = "$OUR_KEY" ] || fail "The public key in windows/src/App/Updates.cs ($KEY) is not the key in your Keychain ($OUR_KEY)."
fi

# Prints: sparkle:edSignature="..." length="..."
echo "signing..."
SIGNED="$("$SPARKLE_BIN/sign_update" ${KEY_ARGS[@]+"${KEY_ARGS[@]}"} "$WORK/Boost.exe" 2>&1)" || fail "sign_update failed: $SIGNED"
SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<<"$SIGNED")"
LENGTH="$(sed -n 's/.*length="\([0-9]*\)".*/\1/p' <<<"$SIGNED")"
[ -n "$SIGNATURE" ] && [ -n "$LENGTH" ] || fail "Could not read sign_update's output: $SIGNED"

cat > "$FEED" <<EOF
# The newest version of Boost for Windows. windows/offer.sh writes this file.
version=$VERSION
url=$EXE_URL
notes=https://github.com/$REPO/releases/tag/$TAG
length=$LENGTH
signature=$SIGNATURE
EOF

if git diff --quiet -- "$FEED"; then
  echo "Boost $VERSION is already in $FEED exactly as signed now. Nothing to commit."
  exit 0
fi
git add "$FEED"
git commit -q -m "Offer Boost $VERSION for Windows as an update" -- "$FEED"
echo "wrote Boost $VERSION to $FEED and committed it."
echo "Push it, and installed copies will update on their next check."
