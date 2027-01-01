#!/bin/bash
# Builds the part that draws a closed Boost in the Dock, into an app that is being put
# together. It is signed with the rest of the app, before the app itself.
# Usage: Scripts/dock-tile.sh <Some.app>
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
plugin="$1/Contents/PlugIns/DockTile.docktileplugin"
mkdir -p "$plugin/Contents/MacOS"
xcrun clang -bundle -fobjc-arc -Os -Wall -Werror -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
  -framework AppKit "$here/DockTile/DockTile.m" -o "$plugin/Contents/MacOS/DockTile"
id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist")"
cat > "$plugin/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>DockTile</string>
  <key>CFBundleIdentifier</key><string>$id.docktile</string>
  <key>CFBundleName</key><string>DockTile</string>
  <key>CFBundlePackageType</key><string>BNDL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>NSPrincipalClass</key><string>BoostDockTile</string>
</dict></plist>
PLIST
/usr/libexec/PlistBuddy -c 'Add :NSDockTilePlugIn string DockTile.docktileplugin' "$1/Contents/Info.plist"
