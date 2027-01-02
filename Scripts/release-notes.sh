#!/bin/bash
# Writes the part of the release notes that says what to download, with both checksums.
# Usage: Scripts/release-notes.sh <Boost.zip> <Boost.exe> [<Mac version> <Windows version>]
#
# Scripts/appcast.sh and windows/offer.sh look for the two SHA-256 lines, so keep them
# when you add what is new above this.
set -euo pipefail
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
MAC="$(sha "$1")"
WINDOWS="$(sha "$2")"
# Said only when they differ, which is when one app was released without the other.
if [ "${3:-}" != "${4:-}" ]; then MAC_IS=", version $3"; WINDOWS_IS=", version $4"; else MAC_IS=""; WINDOWS_IS=""; fi
cat <<EOF
## Which file do I need?

| Your computer | Download | Then |
| --- | --- | --- |
| **Mac**, macOS 14 or later, Apple Silicon or Intel | \`Boost.zip\`$MAC_IS | Open it and drag Boost to Applications |
| **Windows** 10 or 11 | \`Boost.exe\`$WINDOWS_IS | Put it where it can stay and open it |

Already have Boost? It updates itself.

**The first time on a Mac:** Boost is not notarized by Apple, so macOS stops a downloaded
copy. Open System Settings, Privacy & Security, scroll down and choose *Open Anyway*.
Homebrew takes care of that for you:

\`\`\`bash
brew install --cask kernel-hunter/boost/boost
\`\`\`

**The first time on Windows:** Boost is not signed for Windows, so SmartScreen warns.
Choose *More info*, then *Run anyway*.

<details><summary>Checksums</summary>

\`Boost.zip\` SHA-256: \`$MAC\`
\`Boost.exe\` SHA-256: \`$WINDOWS\`

</details>
EOF
