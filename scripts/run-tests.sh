#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"

BUILD_DIR="$ROOT/.build-manual/tests"

SDK="${SDKROOT:-}"
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    SDK="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    SDK="$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX*.sdk 2>/dev/null | sort -V | tail -1 || true)"
fi

mkdir -p "$BUILD_DIR"

swiftc -O \
    -sdk "$SDK" \
    -target "$(uname -m)-apple-macos13.0" \
    -enable-testing \
    -module-name AntiDubCore \
    -emit-module \
    -emit-module-path "$BUILD_DIR/AntiDubCore.swiftmodule" \
    -emit-library -static \
    -o "$BUILD_DIR/libAntiDubCore.a" \
    Sources/AntiDubCore/KeyDebounceFilter.swift

swiftc -O \
    -sdk "$SDK" \
    -target "$(uname -m)-apple-macos13.0" \
    -I "$BUILD_DIR" -L "$BUILD_DIR" -lAntiDubCore \
    Tests/AntiDubCoreTests/TestMain.swift \
    -o "$BUILD_DIR/KeyDebounceFilterTests"

"$BUILD_DIR/KeyDebounceFilterTests"
