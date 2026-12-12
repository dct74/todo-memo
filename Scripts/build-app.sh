#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ -z "${SDKROOT:-}" ]]; then
    for sdk in /Library/Developer/CommandLineTools/SDKs/MacOSX*.sdk; do
        [[ -d "$sdk" ]] && export SDKROOT="$sdk"
    done
fi

export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT/.build/swiftpm-module-cache"

# SwiftUI macros ship with Xcode's toolchain, not Command Line Tools.
if [[ ! -e "$(xcrun --find swift | xargs dirname)/../lib/swift/host/plugins/libSwiftUIMacros.dylib" \
      && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

swift build -c release --product TodoMemo

APP="$ROOT/dist/TodoMemo.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/.build/release/TodoMemo" "$APP/Contents/MacOS/TodoMemo"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/TodoMemo.icns" "$APP/Contents/Resources/TodoMemo.icns"
chmod +x "$APP/Contents/MacOS/TodoMemo"

plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --force --sign - "$APP" 2>/dev/null || echo "codesign skipped (ad-hoc signature unavailable)"

printf 'Built %s\n' "$APP"
