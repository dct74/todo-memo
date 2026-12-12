#!/bin/bash
# Build TodoMemo and produce the release zip, in one step that can be checked.
#
# The zip is written without extended attributes or resource forks
# (`--noextattr --norsrc`): macOS re-adds com.apple.provenance after it is
# stripped, and `ditto` then stores it as an AppleDouble (`._TodoMemo`) inside
# the archive.
#
# Usage: ./Scripts/package-release.sh [output-dir]      (default: build)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

OUT_DIR="${1:-build}"
APP="dist/TodoMemo.app"

echo "== swift build + assemble =="
bash Scripts/build-app.sh >/dev/null

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
ZIP="$OUT_DIR/TodoMemo-$VERSION.zip"
mkdir -p "$OUT_DIR"

echo "== stage, strip, sign =="
STAGE="$(mktemp -d)/TodoMemo.app"
ditto --norsrc --noextattr "$APP" "$STAGE"
xattr -cr "$STAGE" 2>/dev/null || true
find "$STAGE" -name '._*' -delete 2>/dev/null || true
find "$STAGE" -exec xattr -d com.apple.provenance {} \; 2>/dev/null || true
codesign --force --sign - "$STAGE/Contents/MacOS/TodoMemo"
codesign --force --sign - "$STAGE"
codesign --verify --deep --strict "$STAGE"

echo "== zip =="
rm -f "$ZIP"
ditto -c -k --keepParent --norsrc --noextattr "$STAGE" "$ZIP"
rm -rf "$(dirname "$STAGE")"

echo "== verify =="
if unzip -l "$ZIP" | grep -q '\._'; then
  echo "FAIL: the archive still carries AppleDouble entries"
  exit 1
fi
T="$(mktemp -d)"
ditto -x -k "$ZIP" "$T"
codesign --verify --deep --strict "$T/TodoMemo.app"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$T/TodoMemo.app/Contents/Info.plist")" = "$VERSION" ]
rm -rf "$T"

echo "== $ZIP =="
echo "  version  $VERSION (build $BUILD)"
echo "  size     $(stat -f%z "$ZIP") bytes"
echo "  sha256   $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
