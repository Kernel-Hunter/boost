#!/bin/bash
# Tries windows/offer.sh in a copy of the repository, with Sparkle's real sign_update, a key
# made up here, and a curl that only hands out files from this Mac. Nothing is published.
# Usage: bash windows/tests/offer.sh <Boost.exe>        after 'swift package resolve'
set -euo pipefail
EXE="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/../.."
SPARKLE_BIN="$PWD/.build/artifacts/sparkle/Sparkle/bin"
VERSION="$(sed -n 's/.*const string Version = "\([^"]*\)".*/\1/p' windows/src/App/Program.cs)"
TRIAL="$(mktemp -d)"
trap 'rm -rf "$TRIAL"' EXIT
# TRIAL and not WORK, which offer.sh sets for itself: the curl below would get that one.
export EXE TRIAL SPARKLE_BIN

mkdir "$TRIAL/repo" "$TRIAL/bin" "$TRIAL/keychain"
cp -R windows docs Scripts "$TRIAL/repo"
cat > "$TRIAL/bin/curl" <<'STUB'
#!/bin/bash
# Called as: curl -fsSL <address> -o <file>
case "$2" in
  https://api.github.com/repos/Kernel-Hunter/boost/releases/tags/v*) cp "$TRIAL/release.json" "$4" ;;
  https://github.com/Kernel-Hunter/boost/releases/download/v*/Boost.exe) cp "$EXE" "$4" ;;
  *) echo "unexpected: $*" >&2; exit 1 ;;
esac
STUB
printf '#!/bin/bash\necho "somebody else"\n' > "$TRIAL/keychain/generate_keys"
cp "$TRIAL/keychain/generate_keys" "$TRIAL/keychain/sign_update"
chmod +x "$TRIAL/bin/curl" "$TRIAL/keychain/"*
export PATH="$TRIAL/bin:$PATH"
openssl rand -base64 32 | tr -d '\n' > "$TRIAL/key"

cd "$TRIAL/repo"
git init -q
git config user.name test
git config user.email test@example.com
git add -A
git commit -q -m start

# The notes as Scripts/release-notes.sh writes them, with the checksum of another file for the Mac.
bash Scripts/release-notes.sh docs/windows-update.txt "$EXE" > "$TRIAL/notes.md"
notes() {
  python3 -I - "$TRIAL" "$SHA" "$1" <<'PY'
import json, sys
trial, real, said = sys.argv[1:]
text = open(trial + "/notes.md").read()
assert text.count(real) == 1
json.dump({"body": "What is new\r\n\r\n" + text.replace(real, said)}, open(trial + "/release.json", "w"))
PY
}
refuses() {
  local said
  if said="$(bash windows/offer.sh "$2" 2>&1)"; then echo "FAIL  went through instead of: $1"; exit 1; fi
  grep -q "$1" <<<"$said" || { echo "FAIL  expected \"$1\", got: $said"; exit 1; }
  git diff --quiet || { echo "FAIL  changed something although: $1"; exit 1; }
  echo "ok    refuses: $1"
}

SHA="$(shasum -a 256 "$EXE" | cut -d' ' -f1)"
refuses "usage" "v1"
notes "$(printf '0%.0s' {1..64})"
SPARKLE_KEY_FILE="$TRIAL/key" refuses "Checksum mismatch" "$VERSION"
notes "$SHA"
SPARKLE_KEY_FILE="$TRIAL/key" refuses "does not say that it is 98.7.6" 98.7.6
SPARKLE_BIN="$TRIAL/keychain" refuses "is not the key in your Keychain (somebody else)" "$VERSION"

SPARKLE_KEY_FILE="$TRIAL/key" bash windows/offer.sh "$VERSION"
cat docs/windows-update.txt
grep -qx "version=$VERSION" docs/windows-update.txt
grep -qx "url=https://github.com/Kernel-Hunter/boost/releases/download/v$VERSION/Boost.exe" docs/windows-update.txt
grep -qx "length=$(wc -c < "$EXE" | tr -d ' ')" docs/windows-update.txt
grep -Eqx "signature=[A-Za-z0-9+/]{86}==" docs/windows-update.txt
[ "$(git show --name-only --format= HEAD)" = "docs/windows-update.txt" ]
echo "ok    writes and commits the feed, and nothing else"

SPARKLE_KEY_FILE="$TRIAL/key" bash windows/offer.sh "$VERSION" | grep -q "Nothing to commit"
echo "ok    doing it twice changes nothing"
