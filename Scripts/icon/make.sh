#!/bin/bash
# Draws every app icon, the menu bar mark and AppIcon.icns.
#
#   Scripts/icon/make.sh                 draw them all again (a few minutes)
#   RENDERS=<folder> Scripts/icon/make.sh   reuse the renders in that folder
#   ICNS="<icon> <file.icns>"            also write another icon as an .icns
set -euo pipefail
cd "$(dirname "$0")"
OUT=../../Resources
WORK="$(mktemp -d)"
RENDERS="${RENDERS:-$WORK/renders}"
mkdir -p "$RENDERS" "$OUT/AppIcons"
swiftc -O render.swift -o "$WORK/render"
swiftc -O tile.swift -o "$WORK/tile"

# name in the app, render, scene (shape, colours, light or dark), background
icons=(
  "star star-all-light 409 light"          "starDark star-all-dark 419 dark"
  "sunset star-sunset-dark 219 dark"       "dusk star-dusk-dark 519 dark"
  "ocean star-ocean-dark 19 dark"          "mint star-green-light 109 light"
  "loop loop-all-dark 413 dark"            "triangle triangle-all-dark 20419 dark"
  "square square-all-light 30409 light"    "crown crown-all-dark 40419 dark"
  "flower flower-all-light 10409 light"    "bolt bolt-all-dark 60419 dark"
)
for icon in "${icons[@]}"; do
  read -r name render scene back <<< "$icon"
  [ -s "$RENDERS/$render.png" ] || "$WORK/render" "$scene" 824 1500 "$RENDERS/$render.png"
  "$WORK/tile" icon "$RENDERS/$render.png" "$WORK/$name.png" "$back"
  # The object by itself, lit as on the dark tile, for inside the windows.
  [ -s "$RENDERS/$name-cut.png" ] || "$WORK/render" $((scene / 100 * 100 + 2010 + scene % 10)) 512 500 "$RENDERS/$name-cut.png"
  "$WORK/tile" cutout "$RENDERS/$name-cut.png" "$WORK/$name-cut.png"
  sips -s format heic -s formatOptions 90 "$WORK/$name-cut.png" --out "$OUT/AppIcons/$name-cut.heic" >/dev/null
  sips -s format heic -s formatOptions 95 -Z 512 "$WORK/$name.png" --out "$OUT/AppIcons/$name.heic" >/dev/null
done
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
icns star "$OUT/AppIcon.icns"
[ -z "${ICNS:-}" ] || icns ${ICNS}
du -ch "$OUT"/AppIcons/* | tail -1
