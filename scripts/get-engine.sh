#!/bin/bash
# Fetches llama.cpp, the engine that runs Qwen, into build/engine. It is one exact release, checked before it is unpacked.
set -euo pipefail
cd "$(dirname "$0")/.."
release=b13526
sum=5e0f93927309dd54248778bef5f442d78cc8fe85502e3eba803a43c803d45e8e
dir=build/engine
[ "$(cat "$dir/release" 2>/dev/null)" = "$release $sum" ] && exit 0
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 3 -o "$work/llama.zip" "https://github.com/ggml-org/llama.cpp/releases/download/$release/llama-$release-xcframework.zip"
echo "$sum  $work/llama.zip" | shasum -a 256 -c - > /dev/null || { echo "llama.cpp $release is not the file that was expected." >&2; exit 1; }
unzip -q "$work/llama.zip" 'build-apple/llama.xcframework/macos-arm64_x86_64/*' -d "$work"
rm -rf "$dir"; mkdir -p "$dir"
ditto --arch arm64 "$work/build-apple/llama.xcframework/macos-arm64_x86_64/llama.framework" "$dir/llama.framework" # this app is for Apple silicon only
echo "$release $sum" > "$dir/release"
echo "Fetched llama.cpp $release"
