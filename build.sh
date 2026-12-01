#!/bin/bash
# Build a universal (Apple Silicon + Intel) app and zip it into dist/.
set -euo pipefail
cd "$(dirname "$0")"

APP="dist/AI Tab Hotkey.app"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macos13.0" main.swift -o "dist/tab-hotkey-$arch"
done
lipo -create dist/tab-hotkey-arm64 dist/tab-hotkey-x86_64 -output "$APP/Contents/MacOS/ai-tab-hotkey"
rm dist/tab-hotkey-arm64 dist/tab-hotkey-x86_64
cp Info.plist "$APP/Contents/Info.plist"
cp setup-cli.sh AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" dist/AITabHotkey.zip
echo "Built $APP and dist/AITabHotkey.zip"
