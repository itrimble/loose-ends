#!/bin/bash
# Records the app with invented projects beside an invented window. Writes raw.mov and beats.txt to FOLDER.
#   demo/record.sh FOLDER [X,Y]      X,Y is the bottom left of the scene, in screen points. The scene is 1600 by 900.
# The terminal needs Screen Recording permission. Only the two demo programs are recorded, never the rest of the screen.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?usage: demo/record.sh FOLDER [X,Y]}; mkdir -p "$out"; out=$(cd "$out" && pwd)
IFS=, read -r x y <<< "${2:-100,100}"
work=$(mktemp -d); pids=()
trap 'for p in "${pids[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$work"' EXIT
cd "$here"

python3 demo/make-demo.py "$work/demo" > /dev/null
app="$work/Loose Ends Film.app"
cp -R "build/Loose Ends.app" "$app"
plutil -replace CFBundleIdentifier -string "com.iantrimble.looseends.film.$$" "$app/Contents/Info.plist" # new every time, so no setting is left over
codesign --force --sign - "$app" 2>/dev/null
clang -fobjc-arc -Wall -dynamiclib -framework AppKit -framework QuartzCore demo/Story.m -o "$work/story.dylib" & a=$!
clang -fobjc-arc -Wall -framework AppKit -framework ScreenCaptureKit -framework AVFoundation -framework CoreMedia demo/Stage.m -o "$work/stage" & b=$!
wait $a; wait $b
printf '#!/bin/bash\nkill -HUP $PPID\n' > "$work/agent"; chmod 700 "$work/agent" # no real session starts

export LE_PROJECTS="$work/demo/projects" LE_STATE_DIR="$work/demo/state"
"$work/stage" neighbour "$((x + 80)),$((y + 45)),959,810" & pids+=($!); neighbour=$!
LE_FRAME="{{$((x + 1040)), $((y + 45))}, {480, 810}}" LE_AGENT="$work/agent" DYLD_INSERT_LIBRARIES="$work/story.dylib" \
  "$app/Contents/MacOS/LooseEnds" -names Sam -AppleShowScrollBars WhenScrolling & pids+=($!); panel=$!
for _ in $(seq 300); do [ -e "$LE_STATE_DIR/ready" ] && break; kill -0 $panel; sleep 0.1; done
[ -e "$LE_STATE_DIR/ready" ] || { echo "The app did not get ready." >&2; exit 1; }
rm -f "$out/raw.mov"
"$work/stage" record "$out/raw.mov" "$x,$y,1600,900" "$LE_STATE_DIR" $neighbour $panel
[ "$(cat "$LE_STATE_DIR/done" 2>/dev/null)" = ok ] || { echo "The story stopped early: $(cat "$LE_STATE_DIR/done" 2>/dev/null)" >&2; exit 1; }
cp "$LE_STATE_DIR/beats.txt" "$out/"
defaults delete "com.iantrimble.looseends.film.$$" 2>/dev/null || true
ls -l "$out/raw.mov"; cat "$out/beats.txt"
