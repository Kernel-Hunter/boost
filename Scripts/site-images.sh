#!/bin/bash
# Makes the website's pictures from the large ones the app draws, at two
# pixels for each point they are shown at, which is what a Mac's screen has.
# Scripts/pictures.sh runs it. Alone it needs that script's folder, or one made
# with `boost --snapshot <folder> --sample --sharp`.
# Needs cwebp and ffmpeg: brew install webp ffmpeg
set -euo pipefail
from=$(cd "${1:?usage: site-images.sh <folder with the drawn pictures>}" && pwd)
cd "$(dirname "$0")/.."

to=docs/assets/shots
mkdir -p "$to"
webp() { cwebp -quiet -m 6 -sharp_yuv "$@"; }

# The app's screens: 1140 points wide on computers, up to 430 on phones.
for pair in memory:memory strays:strays disk-overview:disk disk-caches-chosen:caches disk-aiModels:ai-models disk-apps:uninstall; do
  webp -q 86 -resize 2400 0 "$from/${pair%%:*}.png" -o "$to/${pair##*:}.webp" &
  webp -q 84 -resize 1200 0 "$from/${pair%%:*}.png" -o "$to/${pair##*:}-1200.webp" &
done
wait

# Six themes in one picture. The page shows one at a time, 640 points wide.
sheet() {
  themes=()
  for name in silk midnight forest plum ember graphite; do themes+=(-i "$1/theme-$name.png"); done
  ffmpeg -y -loglevel error "${themes[@]}" -filter_complex "[0]scale=1280:868:flags=lanczos[a];[1]scale=1280:868:flags=lanczos[b];[2]scale=1280:868:flags=lanczos[c];[3]scale=1280:868:flags=lanczos[d];[4]scale=1280:868:flags=lanczos[e];[5]scale=1280:868:flags=lanczos[f];[a][b][c]hstack=3[x];[d][e][f]hstack=3[y];[x][y]vstack" "$1/themes-large.png"
  webp -q 84 "$1/themes-large.png" -o "$to/$2.webp"
}
sheet "$from" themes
# The same in Matte, which the page shows on request.
[ ! -d "$from/matte" ] || sheet "$from/matte" themes-matte

# The tilted window behind the headline: the banner without its text.
webp -q 84 -crop 2060 0 3060 2240 -resize 2480 0 "$from/banner-large.png" -o "$to/hero.webp"

# The five app icons of the menu bar panel, one file each.
row=0
for name in safari xcode photos music mail; do
  webp -q 92 -crop 54 "$((710 + row * 108))" 60 60 "$from/popover-busy.png" -o "$to/icon-$name.webp"
  row=$((row + 1))
done

du -ch "$to"/*.webp | tail -1
