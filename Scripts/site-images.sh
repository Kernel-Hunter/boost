#!/bin/bash
# Makes the website's light copies of the pictures in docs/images.
# Run it again whenever those PNGs are refreshed. Needs cwebp: brew install webp
set -euo pipefail
cd "$(dirname "$0")/.."

from=docs/images
to=docs/assets/shots
mkdir -p "$to"

# The app's screens, one size for computers and one for phones.
for name in memory strays disk caches ai-models uninstall; do
  cwebp -quiet -q 82 -m 6 "$from/$name.png" -o "$to/$name.webp"
  cwebp -quiet -q 80 -m 6 -resize 900 0 "$from/$name.png" -o "$to/$name-900.webp"
done

# Six themes in one picture. The page shows one at a time.
cwebp -quiet -q 84 -m 6 "$from/themes.png" -o "$to/themes.webp"

# The tilted window behind the headline: the banner without its text.
cwebp -quiet -q 82 -m 6 -crop 1030 0 1530 1120 "$from/banner.png" -o "$to/hero.webp"

# The five app icons of the menu bar panel, one file each.
row=0
for name in safari xcode photos music mail; do
  y=$((473 + row * 72))
  cwebp -quiet -q 90 -m 6 -crop 36 "$y" 40 40 "$from/popover.png" -o "$to/icon-$name.webp"
  row=$((row + 1))
done

du -ch "$to"/*.webp | tail -1
