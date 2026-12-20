#!/bin/bash
# Takes the user guide's pictures and clips, with invented projects. Nothing appears on screen.
#   demo/guide.sh FOLDER
# It presses Download Qwen for real, so it needs 2.7 GB of free space for a while, and a connection.
# Writes pictures (.webp) and silent clips (.mp4, .webm and a still) to FOLDER. Needs ffmpeg and cwebp.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?usage: demo/guide.sh FOLDER}; mkdir -p "$out"; out=$(cd "$out" && pwd -P)
work=$(mktemp -d); id="com.iantrimble.looseends.guide.$$"
trap 'rm -rf "$work"; defaults delete "$id" 2>/dev/null || true' EXIT
cd "$here"
app="$work/Loose Ends Guide.app"; mkdir "$work/raw"
cp -R "build/Loose Ends.app" "$app"
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
codesign --force --sign - "$app" 2>/dev/null
python3 demo/make-demo.py "$work/home" > /dev/null
clang -fobjc-arc -Wall -Wno-undeclared-selector -dynamiclib -framework AppKit demo/Guide.m -o "$work/guide.dylib"
# The invented folder is the home folder, so the app finds ~/projects there like it would in yours.
env -u LE_PROJECTS CFFIXED_USER_HOME="$work/home" LE_STATE_DIR="$work/home/state" LE_FRAME="{{-7000, 0}, {480, 810}}" LE_GUIDE="$work/raw" LE_FFMPEG="$(command -v ffmpeg)" \
  DYLD_INSERT_LIBRARIES="$work/guide.dylib" "$app/Contents/MacOS/LooseEnds" -names Sam -agent claude -AppleShowScrollBars WhenScrolling | tee "$work/log"
[ "$(tail -1 "$work/log")" = done ]
for f in "$work"/raw/*.png; do n=$(basename "$f" .png); cp "$f" "$out/$n.png"; cwebp -quiet -q 86 "$f" -o "$out/$n.webp"; done
for f in "$work"/raw/*.mkv; do n=$(basename "$f" .mkv)
  ffmpeg -y -loglevel error -i "$f" -an -vf "scale=720:-2:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 23 -movflags +faststart "$out/$n.mp4" &
  ffmpeg -y -loglevel error -i "$f" -an -vf "scale=720:-2:flags=lanczos,format=yuv420p" -c:v libvpx-vp9 -b:v 0 -crf 34 -row-mt 1 "$out/$n.webm" &
  ffmpeg -y -loglevel error -i "$f" -frames:v 1 -update 1 "$work/$n.png"; cwebp -quiet -q 80 -resize 720 0 "$work/$n.png" -o "$out/$n-poster.webp"
  wait
done
ls -l "$out"
