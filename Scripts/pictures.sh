#!/bin/bash
# Draws every picture in docs/images again from the app itself, with invented
# figures, then the banner, the share picture and the website's copies.
# Run it when the app or its icon looks different. Needs ffmpeg, cwebp and a
# Chrome (CHROME=path to use another one).
set -euo pipefail
cd "$(dirname "$0")/.."
images=docs/images
work=$(mktemp -d)
chrome=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}

swift build 2>&1 | tail -1
"$(swift build --show-bin-path)/boost" --snapshot "$work" --sample --sharp >/dev/null 2>&1
"$(swift build --show-bin-path)/boost" --snapshot "$work/matte" --sample --sharp --matte >/dev/null 2>&1
"$(swift build --show-bin-path)/boost" --snapshot "$work/simple" --sample --sharp --matte --simple >/dev/null 2>&1

for pair in memory:memory strays:strays disk-overview:disk disk-caches-chosen:caches disk-aiModels:ai-models disk-apps:uninstall; do
  sips -Z 1770 "$work/${pair%%:*}.png" --out "$images/${pair##*:}.png" >/dev/null
done
sips -Z 934 "$work/popover-busy.png" --out "$images/popover.png" >/dev/null

themes=()
for name in silk midnight forest plum ember graphite; do themes+=(-i "$work/theme-$name.png"); done
ffmpeg -y -loglevel error "${themes[@]}" -filter_complex "[0]scale=640:434[a];[1]scale=640:434[b];[2]scale=640:434[c];[3]scale=640:434[d];[4]scale=640:434[e];[5]scale=640:434[f];[a][b][c]hstack=3[x];[d][e][f]hstack=3[y];[x][y]vstack" "$images/themes.png"

# The other material, dark beside light.
ffmpeg -y -loglevel error -i "$work/matte/memory-busy.png" -i "$work/matte/memory-light.png" -filter_complex "[0]scale=1200:-1:flags=lanczos[a];[1]scale=1200:-1:flags=lanczos[b];[a][b]hstack" "$images/matte.png"
# The simple view: memory beside disk space.
ffmpeg -y -loglevel error -i "$work/simple/memory-light.png" -i "$work/simple/disk-overview.png" -filter_complex "[0]scale=1200:-1:flags=lanczos[a];[1]scale=1200:-1:flags=lanczos[b];[a][b]hstack" "$images/simple.png"

# The icon with its margin, for the readme, the website and browser tabs.
sips -s format png -Z 256 Resources/AppIcons/mint.heic --out "$images/icon.png" >/dev/null
cp "$images/icon.png" docs/assets/img/icon.png
sips -s format png -Z 512 Resources/AppIcons/mint-cut.heic --out "$work/mark.png" >/dev/null
sips -s format png -Z 96 Resources/AppIcons/mint-cut.heic --out docs/assets/img/mark.png >/dev/null

# One drawing in two heights: the banner and the share picture.
card() {
  cat > "$work/card.html" <<HTML
<!doctype html><meta charset=utf-8><style>
@font-face{font-family:SF;src:url(file:///System/Library/Fonts/SFNS.ttf);font-weight:100 900}
*{margin:0;box-sizing:border-box}body{width:1280px;height:$1px;overflow:hidden;background:#070908;color:#f3f6f4;font-family:SF,-apple-system,sans-serif;position:relative}
.wash{position:absolute;inset:0;background:radial-gradient(700px 520px at 78% 40%,#17392b 0,transparent 70%),linear-gradient(115deg,transparent 40%,#ffffff0a 41%,transparent 58%)}
.app{position:absolute;left:520px;top:62px;width:940px;border-radius:20px;transform:perspective(1900px) rotateY(-13deg) rotateX(3deg);transform-origin:0 50%;box-shadow:0 40px 90px #000c,0 0 0 1px #ffffff1c}
.t{position:absolute;left:64px;top:0;height:$1px;width:440px;display:flex;flex-direction:column;justify-content:center}
.b{display:flex;align-items:center;gap:14px;font-size:40px;font-weight:700;letter-spacing:-1px}.b img{width:68px;margin-left:-4px}
h1{font-size:62px;line-height:1.04;letter-spacing:-1.6px;font-weight:700;margin:30px 0 22px}h1 span{color:#76e0ab;display:block;white-space:nowrap}
p{font-size:23px;line-height:1.38;color:#aab5af}
</style><div class=wash></div><img class=app src=memory-busy.png><div class=t><div class=b><img src=mark.png>Boost</div><h1>See what fills<br>your Mac or PC. <span>Get it back.</span></h1><p>Memory, disk space and AI models.<br>Free and open source.</p></div>
HTML
  "$chrome" --headless --disable-gpu --user-data-dir="$work/profile" --allow-file-access-from-files --hide-scrollbars \
    --force-device-scale-factor="${3:-2}" --window-size="1280,$1" --screenshot="$work/raw.png" "file://$work/card.html" >/dev/null 2>&1
  # Two steps fewer in each color, which nobody sees, keeps it under GitHub's 1 MB.
  local step="if(gte(val,254),255,bitand(val+1,254))"
  ffmpeg -y -loglevel error -i "$work/raw.png" -vf "format=gbrp,lutrgb=r='$step':g='$step':b='$step'" -pix_fmt rgb24 -compression_level 9 -pred mixed "$2"
}
card 560 "$images/banner.png"
card 640 "$images/social-preview.png"
cp "$images/social-preview.png" docs/assets/img/social-preview.png
size=$(stat -f %z "$images/social-preview.png")
echo "share picture: $size bytes"
[ "$size" -lt 1000000 ] || echo "GitHub takes at most 1 MB for the share picture"

# Twice as large for the window behind the website's headline.
card 560 "$work/banner-large.png" 4

./Scripts/site-images.sh "$work"
echo "drawn from $work"
