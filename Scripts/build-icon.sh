#!/bin/bash
# Renders the app icon (same glyph as the menu bar) and compiles the .icns.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -e "$(xcrun --find swift | xargs dirname)/../lib/swift/host/plugins/libSwiftUIMacros.dylib" \
      && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

ICONSET="$ROOT/build/TodoMemo.iconset"
rm -rf "$ICONSET"
# `swift script.swift` runs in the JIT and cannot link AppKit; compile first.
BIN="$ROOT/build/make-icon"
mkdir -p "$ROOT/build"
swiftc -O Scripts/make-icon.swift -o "$BIN"
"$BIN" "$ICONSET"

iconutil -c icns "$ICONSET" -o "$ROOT/Resources/TodoMemo.icns"
rm -rf "$ICONSET"

# Verify the compilation produced the sizes we will ship.
SIZES=$(iconutil -c iconset "$ROOT/Resources/TodoMemo.icns" -o "$ROOT/build/verify.iconset" \
        && ls "$ROOT/build/verify.iconset" | wc -l | tr -d ' ')
rm -rf "$ROOT/build/verify.iconset"
[[ "$SIZES" == "10" ]] || { echo "FAIL: expected 10 icon sizes, got $SIZES"; exit 1; }
printf 'Built %s (%s bytes, %s sizes)\n' "Resources/TodoMemo.icns" \
       "$(stat -f%z "$ROOT/Resources/TodoMemo.icns")" "$SIZES"
