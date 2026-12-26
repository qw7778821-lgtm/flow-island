#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
app=".build/Flow Island.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" .build/Flow.iconset
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" *.swift -o "$app/MacOS/FlowIsland"
cp Info.plist "$app/"
"$app/MacOS/FlowIsland" --icon .build/Flow.iconset
iconutil -c icns .build/Flow.iconset -o "$app/Resources/Flow.icns"
if [[ -f "${WORKER:-}" ]]; then
  cp "$WORKER" "$app/Resources/worker_bin"
  chmod 755 "$app/Resources/worker_bin"
fi
codesign --force --sign - ".build/Flow Island.app"
codesign --verify --deep --strict ".build/Flow Island.app"
