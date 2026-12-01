#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Always prefer Xcode's bundled Swift toolchain so broken swiftly shims don't block builds.
if [[ -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

SWIFT_BIN="/usr/bin/swift"
if [[ ! -x "$SWIFT_BIN" ]]; then
    SWIFT_BIN="$(command -v swift)"
fi

BUILD_ONLY=false
CONFIG="debug"
for arg in "$@"; do
    case "$arg" in
        --build-only) BUILD_ONLY=true ;;
        --release) CONFIG="release" ;;
        *)
            echo "Usage: $0 [--build-only] [--release]" >&2
            exit 1
            ;;
    esac
done

echo "Building Callcut ($CONFIG) with $("$SWIFT_BIN" --version | head -1)..."
"$SWIFT_BIN" build -c "$CONFIG" --product CallcutMac

BIN_DIR="$("$SWIFT_BIN" build -c "$CONFIG" --show-bin-path)"
EXECUTABLE="$BIN_DIR/CallcutMac"
APP_BUNDLE="$ROOT/.build/Callcut.app"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/CallcutMac"
cp "$ROOT/Apps/CallcutMac/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

echo "Built $APP_BUNDLE"
if [[ "$BUILD_ONLY" == false ]]; then
    echo "Launching Callcut..."
    open "$APP_BUNDLE"
fi
