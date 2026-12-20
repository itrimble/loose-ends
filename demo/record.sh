#!/bin/bash
# Records the app with invented projects beside an invented window, and a real Claude Code session in one of those projects.
#   demo/record.sh FOLDER [X,Y]      X,Y is the bottom left of the scene, in screen points. The scene is 1600 by 900.
# LE_MODEL names a downloaded Qwen file. Without it, the film uses Apple's model.
# Writes raw.mov and beats.txt to FOLDER. The session uses your Claude account, and runs without your own settings, hooks or instructions.
# The first time, open claude in FOLDER/demo/projects/tidepool, choose to trust the folder, and leave again.
# The terminal you run this in needs Screen Recording permission. Only the two demo programs and the one new terminal window are recorded.
# The film uses Apple's Terminal, because iTerm2 may open the session as a tab beside your own.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?usage: demo/record.sh FOLDER [X,Y]}; mkdir -p "$out"; out=$(cd "$out" && pwd -P)
IFS=, read -r x y <<< "${2:-100,100}"
work=$(mktemp -d); pids=(); state="$out/demo/state"
close_terminal() { # only the window this script opened, and only once nothing runs in it
  [ -s "$state/session-shell" ] || return 0
  kill -HUP "$(cat "$state/session-shell")" 2>/dev/null; rm -f "$state/session-shell"
  [ -s "$state/terminal-window" ] || return 0
  osascript - "$(cat "$state/terminal-window")" > /dev/null <<'SCRIPT'
on run {n}
  tell application "Terminal"
    repeat 50 times
      if not (exists (window id (n as integer))) then return
      if (count of processes of tab 1 of window id (n as integer)) is 0 then
        close window id (n as integer)
        return
      end if
      delay 0.1
    end repeat
  end tell
end run
SCRIPT
}
finish() {
  set +e
  close_terminal
  for p in "${pids[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$work"
}
trap finish EXIT
cd "$here"

rm -rf "$out/demo"; python3 demo/make-demo.py "$out/demo" > /dev/null
[ -z "${LE_MODEL:-}" ] || { mkdir -p "$state/models"; ln "$LE_MODEL" "$state/models/" 2>/dev/null || cp "$LE_MODEL" "$state/models/"; }
[ "${LE_PREPARE:-}" ] && { echo "Made $out/demo. Trust it now."; exit; }
app="$work/Loose Ends Film.app"
cp -R "build/Loose Ends.app" "$app"
plutil -replace CFBundleIdentifier -string "com.iantrimble.looseends.film.$$" "$app/Contents/Info.plist" # new every time, so no setting is left over
codesign --force --sign - "$app" 2>/dev/null
clang -fobjc-arc -Wall -dynamiclib -framework AppKit -framework QuartzCore demo/Story.m -o "$work/story.dylib" & a=$!
clang -fobjc-arc -Wall -framework AppKit -framework ScreenCaptureKit -framework AVFoundation -framework CoreMedia demo/Stage.m -o "$work/stage" & b=$!
wait $a; wait $b

# What the app starts: says which terminal it is in, waits to be recorded, then becomes Claude Code.
cat > "$work/agent" <<AGENT
#!/bin/bash
printf '\\033]7;\\007'; clear # no folder in the title bar
echo \$PPID > "$state/session-shell"; tty > "$state/tty.part"; mv "$state/tty.part" "$state/session-tty"
for _ in \$(seq 300); do [ -e "$state/terminal-up" ] && break; sleep 0.1; done
sleep 0.6
exec env -u CLAUDECODE IS_DEMO=1 DISABLE_AUTOUPDATER=1 claude --safe-mode --strict-mcp-config --model sonnet --effort low --permission-mode auto --append-system-prompt "The user is called Sam." "\$@"
AGENT
chmod 700 "$work/agent"

# Finds that terminal's window, moves it over the invented one, and says when the session is over.
watch_session() {
  set +e
  until [ -s "$state/session-tty" ]; do sleep 0.1; done
  height=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSScreen.screens.objectAtIndex(0).frame.size.height')
  osascript - "$(cat "$state/session-tty")" $((x + 80)) $((height - y - 45 - 810)) $((x + 1039)) $((height - y - 45)) > "$work/window" <<'SCRIPT'
on run {device, l, t, r, b}
  tell application "Terminal"
    repeat with w in windows
      if (count of tabs of w) is 1 and tty of tab 1 of w is device then
        set font size of tab 1 of w to 15
        try -- a plain title: no folder, no command line
          set title displays shell path of tab 1 of w to false
          set title displays device name of tab 1 of w to false
          set title displays window size of tab 1 of w to false
          set title displays file name of tab 1 of w to false
        end try
        set bounds of w to {l as integer, t as integer, r as integer, b as integer}
        return id of w
      end if
    end repeat
  end tell
end run
SCRIPT
  sleep 0.5; mv "$work/window" "$state/terminal-window"
  notes="$out/demo/projects/tidepool/Handoff.md"; before=$(md5 -q "$notes")
  log=~/.claude/projects/$(printf %s "$out/demo/projects/tidepool" | tr -c 'A-Za-z0-9' '-')
  touch "$work/began"
  while sleep 1; do # over when the notes have changed and the session's own log has been still for eight seconds
    [ "$(md5 -q "$notes")" = "$before" ] && continue
    newest=$(find "$log" -name '*.jsonl' -newer "$work/began" -exec stat -f %m {} + | sort -n | tail -1)
    [ -n "$newest" ] && [ $(($(date +%s) - newest)) -ge 8 ] && break
  done
  touch "$state/session-done"
  until [ -e "$state/close-terminal" ]; do sleep 0.1; done
  close_terminal
}

export LE_PROJECTS="$out/demo/projects" LE_STATE_DIR="$state"
"$work/stage" neighbour "$((x + 80)),$((y + 45)),959,810" & pids+=($!); neighbour=$!
LE_FRAME="{{$((x + 1040)), $((y + 45))}, {480, 810}}" LE_AGENT="$work/agent" DYLD_INSERT_LIBRARIES="$work/story.dylib" \
  "$app/Contents/MacOS/LooseEnds" -names Sam -AppleShowScrollBars WhenScrolling & pids+=($!); panel=$!
for _ in $(seq 1200); do [ -e "$state/ready" ] && break; kill -0 $panel; sleep 0.1; done # Qwen has to load and reword first: 21 seconds on a quiet M4 Max
[ -e "$state/ready" ] || { echo "The app did not get ready." >&2; exit 1; }
watch_session & pids+=($!)
rm -f "$out/raw.mov"
"$work/stage" record "$out/raw.mov" "$x,$y,1600,900" "$state" $neighbour $panel
[ "$(cat "$state/done" 2>/dev/null)" = ok ] || { echo "The story stopped early: $(cat "$state/done" 2>/dev/null)" >&2; exit 1; }
cp "$state/beats.txt" "$out/"
defaults delete "com.iantrimble.looseends.film.$$" 2>/dev/null || true
ls -l "$out/raw.mov"; cat "$out/beats.txt"
