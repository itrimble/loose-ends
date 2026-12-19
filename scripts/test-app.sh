#!/bin/bash
# Makes a separate copy of the built app with its own identity and invented projects, so your settings and reminders are never touched.
#   scripts/test-app.sh clicks            press every button and type, then report (the panel takes the keyboard for a few seconds)
#   scripts/test-app.sh pictures FOLDER   write a picture of each page to FOLDER
#   scripts/test-app.sh open              open it to look at. Ctrl-C closes it
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
id=com.iantrimble.looseends.test
app="$work/Loose Ends Test.app"
cp -R "build/Loose Ends.app" "$app"
plutil -replace CFBundleIdentifier -string $id "$app/Contents/Info.plist"
codesign --force --sign - "$app" 2>/dev/null
python3 demo/make-demo.py "$work/demo" > /dev/null
export LE_PROJECTS="$work/demo/projects" LE_STATE_DIR="$work/demo/state"
run=("$app/Contents/MacOS/LooseEnds" -names Sam -mentionSites YES)
case "${1:-}" in
  clicks)
    printf '#!/bin/bash\n{ pwd; printf "%%s\\n" "$@"; } > "$LE_STATE_DIR/agent-got.part"; mv "$LE_STATE_DIR/agent-got.part" "$LE_STATE_DIR/agent-got"\nkill -HUP $PPID # closes the terminal session this test opened\n' > "$work/agent"
    # The session opens in a terminal, which does not inherit this folder, so write it into the stand-in.
    sed -i '' "s|\$LE_STATE_DIR|$LE_STATE_DIR|g" "$work/agent"; chmod 700 "$work/agent"
    clang -fobjc-arc -dynamiclib -framework AppKit tests/InputTests.m -o "$work/input.dylib"
    LE_AGENT="$work/agent" DYLD_INSERT_LIBRARIES="$work/input.dylib" "${run[@]}" ;;
  pictures) mkdir -p "$2"; out=$(cd "$2" && pwd)
    "${run[@]}" --snapshot "$out" tidepool
    env -u LE_PROJECTS CFFIXED_USER_HOME="$work/demo" "${run[@]}" --snapshot "$out" ;;
  open) "${run[@]}" ;;
  *) sed -n '2,6p' "$0"; exit 2 ;;
esac
