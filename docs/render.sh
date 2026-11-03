#!/bin/bash
# Regenerates the images in docs/ from the plugin's QML with fictional data.
# Shell widgets are stand-ins (tests/qml/stubs), so they only approximate the
# real look. Needs Qt 6, ffmpeg, ImageMagick and JetBrainsMono Nerd Font.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT

mkdir -p "$build/render" "$build/shots" "$build/frames"
cp "$root"/*.qml "$root"/*.js "$build/"
cp "$root"/docs/render/*.qml "$build/render/"

# The overlay runs on a layer shell in the real desktop. Here it is a plain
# item, stepped frame by frame instead of on a timer.
sed -i \
  -e '/^import Quickshell/d' \
  -e '/shownKeyboardFocus:/d' \
  -e '/WlrLayershell.namespace:/d' \
  -e '/mask: Region {}/d' \
  -e 's/timeline.restart()//' \
  -e 's/safety.restart()//' \
  "$build/Celebration.qml"

export QT_QPA_PLATFORM=offscreen
runner=/usr/lib/qt6/bin/qmltestrunner
QT_SCALE_FACTOR=2 "$runner" -import "$root/tests/qml/stubs" -input "$build/render/tst_panels.qml"
"$runner" -import "$root/tests/qml/stubs" -input "$build/render/tst_celebration.qml"

for shot in "$build"/shots/*.png; do
  magick "$shot" -trim +repage -bordercolor '#1f1f28' -border 28 "$root/docs/$(basename "$shot")"
done

ffmpeg -y -loglevel error -framerate 15 -i "$build/frames/%03d.png" -f lavfi -i "color=c=#1f1f28:s=720x450:r=15" \
  -filter_complex "[1][0]overlay=shortest=1,format=rgb24,split[a][b];[a]palettegen=max_colors=160:reserve_transparent=0[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 "$root/docs/comemoracao.gif"
