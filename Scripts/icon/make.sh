#!/bin/bash
# Draws every app icon, the menu bar mark and AppIcon.icns.
#
#   Scripts/icon/make.sh                 draw them all again (a few minutes)
#   RENDERS=<folder> Scripts/icon/make.sh   reuse the renders in that folder
#   PRO=<Resources folder>               also write the icon of Boost Pro there
set -euo pipefail
cd "$(dirname "$0")"
OUT=../../Resources
WORK="$(mktemp -d)"
RENDERS="${RENDERS:-$WORK/renders}"
mkdir -p "$RENDERS" "$OUT/AppIcons"
swiftc -O render.swift -o "$WORK/render"
swiftc -O tile.swift -o "$WORK/tile"

# name in the app, and its scene (shape and colours) on the light tile. Ten
# more is the same on the dark one.
icons=("mint 109" "ocean 9" "star 409" "sunset 209" "dusk 509" "loop 403"
       "triangle 20409" "square 30409" "crown 40409" "flower 10409" "bolt 60409")
for icon in "${icons[@]}"; do
  read -r name scene <<< "$icon"
  for back in light dark; do
    file="$name"; [ "$back" = light ] || { file="$name-dark"; scene=$((scene + 10)); }
    [ -s "$RENDERS/$name-$back.png" ] || "$WORK/render" "$scene" 824 1500 "$RENDERS/$name-$back.png"
    "$WORK/tile" icon "$RENDERS/$name-$back.png" "$WORK/$file.png" "$back"
    sips -s format heic -s formatOptions 95 -Z 512 "$WORK/$file.png" --out "$OUT/AppIcons/$file.heic" >/dev/null
  done
  # The object by itself, lit as on the dark tile, for inside the windows.
  [ -s "$RENDERS/$name-cut.png" ] || "$WORK/render" $((scene / 100 * 100 + 2010 + scene % 10)) 1024 500 "$RENDERS/$name-cut.png"
  "$WORK/tile" cutout "$RENDERS/$name-cut.png" "$WORK/$name-cut.png" 512
  sips -s format heic -s formatOptions 90 "$WORK/$name-cut.png" --out "$OUT/AppIcons/$name-cut.heic" >/dev/null
done
# The logo by itself, for the website, the README and Windows.
sips -Z 256 "$WORK/mint-cut.png" --out ../../docs/images/logo.png >/dev/null
cp ../../docs/images/logo.png ../../docs/assets/img/logo.png
[ -s "$RENDERS/mask.png" ] || "$WORK/render" 1019 512 60 "$RENDERS/mask.png"
"$WORK/tile" mark "$RENDERS/mask.png" "$OUT/AppIcons/menubar.png"

icns() {
  local set="$WORK/$1.iconset"; mkdir -p "$set"
  for size in 16 32 128 256 512; do
    sips -Z $size "$WORK/$1.png" --out "$set/icon_${size}x${size}.png" >/dev/null
    sips -Z $((size * 2)) "$WORK/$1.png" --out "$set/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$set" -o "$2"
}
# The icon of the app itself: a layered one, which macOS 26 and later draws in
# whatever style is chosen in System Settings, and an .icns for before that.
app_icon() { # name, folder, dark tile from top to bottom
  local set="$WORK/$1/AppIcon.icon"; mkdir -p "$set/Assets" "$WORK/$1/out"
  "$WORK/tile" cutout "$RENDERS/$1-cut.png" "$set/Assets/object.png" 780
  sed -e "s/DARK_TOP/$3/" -e "s/DARK_BOTTOM/$4/" layered.json > "$set/icon.json"
  xcrun actool "$set" --compile "$WORK/$1/out" --platform macosx --minimum-deployment-target 14.0 \
    --app-icon AppIcon --output-partial-info-plist "$WORK/$1/partial.plist" >/dev/null
  cp "$WORK/$1/out/Assets.car" "$2/Assets.car"
  icns "$1" "$2/AppIcon.icns"
}
app_icon mint "$OUT" "0.110,0.140,0.250" "0.065,0.085,0.165"
[ -z "${PRO:-}" ] || app_icon ocean "$PRO" "0.110,0.140,0.250" "0.065,0.085,0.165"
du -ch "$OUT"/AppIcons/* | tail -1
