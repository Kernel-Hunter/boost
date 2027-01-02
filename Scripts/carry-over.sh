#!/bin/bash
# Fetches the app that a release leaves alone, so that a page for one system still
# has both files and the links to the latest release go on working.
# Usage: Scripts/carry-over.sh <Boost.zip|Boost.exe> <version it is from> <folder>
set -euo pipefail
FILE="$1"; VERSION="$2"; INTO="$3"
PAGE="https://github.com/Kernel-Hunter/boost/releases"
mkdir -p "$INTO"
curl -fsSL "$PAGE/download/v$VERSION/$FILE" -o "$INTO/$FILE"
NOTES="$(curl -fsSL "https://api.github.com/repos/Kernel-Hunter/boost/releases/tags/v$VERSION")"
# What goes out again is exactly what went out then.
WANT="$(python3 -I -c 'import json,re,sys
m = re.search("`" + re.escape(sys.argv[1]) + "` SHA-256:\\s*`([0-9a-f]{64})`", json.load(sys.stdin).get("body") or "")
print(m.group(1) if m else "-")' "$FILE" <<<"$NOTES")"
HAVE="$(shasum -a 256 "$INTO/$FILE" | cut -d' ' -f1)"
if [ "$WANT" != "$HAVE" ]; then
  echo "$FILE of $VERSION is not the one its release notes name ($WANT, got $HAVE)." >&2
  rm -f "$INTO/$FILE"; exit 1
fi
echo "$FILE stays at $VERSION"
