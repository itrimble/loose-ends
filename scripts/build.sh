#!/bin/bash
# Runs the tests, then builds "build/Loose Ends.app". Objective-C, plus one Swift file that talks to Apple's on-device model.
# The first run fetches llama.cpp, the engine for Qwen. LE_MODEL names a downloaded Qwen file, to test the real thing as well.
# LE_SIGN names a signing identity. The default signs for this Mac only.
set -euo pipefail
cd "$(dirname "$0")/.."
target=arm64-apple-macos26.0
sdk=$(xcrun --show-sdk-path)
out=build; app="$out/Loose Ends.app"
mkdir -p "$out/obj"
flags=(-fobjc-arc -Wall -Wextra -Wno-unused-parameter -Werror -Isrc)
state=$(mktemp -d); trap 'rm -rf "$state"' EXIT

check() { # name, then frameworks and sources
  local name=$1; shift
  clang "${flags[@]}" "$@" "tests/$name.m" -o "$out/$name" && LE_STATE_DIR="$state/$name" "$out/$name" > "$state/$name.log" 2>&1
}
names=(ParserTests StoreTests ScannerTests SessionTests LookTests WatcherTests DownloadTests)
mkdir "${names[@]/#/$state/}"
check ParserTests -framework Foundation src/Project.m src/NotesParser.m & jobs_=($!)
check StoreTests -framework Foundation src/Project.m src/Store.m & jobs_+=($!)
check ScannerTests -framework Foundation src/Project.m src/NotesParser.m src/ProjectScanner.m & jobs_+=($!)
check SessionTests -framework AppKit src/Project.m src/Session.m & jobs_+=($!)
check LookTests -framework Foundation -framework CoreGraphics src/Theme.m src/Shape.m & jobs_+=($!)
check WatcherTests -framework Foundation -framework CoreServices src/Watcher.m & jobs_+=($!)
check DownloadTests -framework Foundation src/Download.m & jobs_+=($!)
scripts/get-engine.sh
engine=(-iframework "$out/engine" -framework llama)
if [ -n "${LE_MODEL:-}" ]; then
  names+=(QwenTests); mkdir "$state/QwenTests"
  check QwenTests -framework Foundation "${engine[@]}" -Wl,-rpath,"$PWD/$out/engine" src/QwenModel.m src/Qwen.m src/Download.m src/Project.m src/Store.m & jobs_+=($!)
fi
bad=0
for i in "${!names[@]}"; do
  wait "${jobs_[$i]}" || bad=1
  echo "== ${names[$i]}"; cat "$state/${names[$i]}.log" 2>/dev/null || true
done
[ $bad = 0 ] || { echo "Tests failed, so nothing was built." >&2; exit 1; }

swiftc -O -swift-version 6 -parse-as-library -module-name ModelBridge -target $target -sdk "$sdk" -c src/ModelBridge.swift \
  -emit-objc-header -emit-objc-header-path "$out/obj/ModelBridge-Swift.h" -emit-module-path "$out/obj/ModelBridge.swiftmodule" -o "$out/obj/ModelBridge.o"
objects=("$out/obj/ModelBridge.o")
for f in src/*.m; do
  o="$out/obj/$(basename "$f" .m).o"; objects+=("$o")
  clang -O2 "${flags[@]}" -fmodules -iframework "$out/engine" -target $target -isysroot "$sdk" -I"$out/obj" -c "$f" -o "$o"
done
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
swiftc -target $target -sdk "$sdk" "${objects[@]}" -framework AppKit -framework FoundationModels -framework ScreenCaptureKit -framework ServiceManagement -framework QuartzCore \
  -F "$out/engine" -framework llama -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$app/Contents/MacOS/LooseEnds"
cp Info.plist "$app/Contents/"; cp brand/AppIcon.icns brand/Credits.html "$app/Contents/Resources/"
ditto "$out/engine/llama.framework" "$app/Contents/Frameworks/llama.framework"
rm -rf "$app"/Contents/Frameworks/llama.framework/{Headers,Modules,Versions/A/Headers,Versions/A/Modules}
for part in "$app/Contents/Frameworks/llama.framework" "$app"; do # inside first
  if [ -n "${LE_SIGN:-}" ]; then codesign --force --options runtime --timestamp --sign "$LE_SIGN" "$part"; else codesign --force --sign - "$part"; fi
done
echo "Built $app"
