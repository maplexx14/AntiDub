#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"

./scripts/run-tests.sh
./scripts/build.sh

mkdir -p dist
ZIP="dist/AntiDub-${VERSION}-macOS-universal.zip"
ditto -c -k --sequesterRsrc --keepParent AntiDub.app "$ZIP"
shasum -a 256 "$ZIP" > "$ZIP.sha256"

echo "$ZIP"
