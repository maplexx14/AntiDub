#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="AntiDub"
BUILD_DIR="$ROOT/.build-manual"
APP_DIR="$ROOT/$APP_NAME.app"
ARCHS="${ARCHS:-x86_64 arm64}"
DEPLOYMENT_TARGET="13.0"

SDK="${SDKROOT:-}"
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    SDK="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    SDK="$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX*.sdk 2>/dev/null | sort -V | tail -1 || true)"
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    echo "macOS SDK not found" >&2
    exit 1
fi

mkdir -p "$BUILD_DIR" "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

set --
for ARCH in $ARCHS; do
    TARGET="$ARCH-apple-macos$DEPLOYMENT_TARGET"
    OUT="$BUILD_DIR/$ARCH"
    mkdir -p "$OUT"

    swiftc -O -sdk "$SDK" -target "$TARGET" \
        -module-name AntiDubCore \
        -emit-module \
        -emit-module-path "$OUT/AntiDubCore.swiftmodule" \
        -emit-library -static \
        -o "$OUT/libAntiDubCore.a" \
        Sources/AntiDubCore/KeyDebounceFilter.swift

    swiftc -O -sdk "$SDK" -target "$TARGET" \
        -I "$OUT" -L "$OUT" -lAntiDubCore \
        -framework Cocoa -framework ApplicationServices -framework ServiceManagement \
        Sources/AntiDub/main.swift \
        -o "$OUT/AntiDub"

    set -- "$@" "$OUT/AntiDub"
done

if [ "$#" -gt 1 ]; then
    lipo -create "$@" -output "$APP_DIR/Contents/MacOS/AntiDub"
else
    cp "$1" "$APP_DIR/Contents/MacOS/AntiDub"
fi

cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarIcon.png "$APP_DIR/Contents/Resources/MenuBarIcon.png"
cp Resources/MenuBarIcon@2x.png "$APP_DIR/Contents/Resources/MenuBarIcon@2x.png"

codesign --force --deep --sign - "$APP_DIR"
echo "Built $APP_DIR ($ARCHS)"
