#!/bin/bash
# Build MyApps.app from ~/Documents/AI Projects/MyApps/main.swift
set -e

SRC_DIR="$HOME/Documents/AI Projects/MyApps"
APP="$HOME/Applications/MyApps.app"
ICON_SRC="/tmp/myapps-icon.png"

echo "== Preparing bundle structure"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mkdir -p "$SRC_DIR"

echo "== Building AppIcon.icns from $ICON_SRC"
ICONSET="/tmp/MyApps.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
sips -z 16 16     "$ICON_SRC" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32     "$ICON_SRC" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$ICON_SRC" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64     "$ICON_SRC" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$ICON_SRC" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256   "$ICON_SRC" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$ICON_SRC" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512   "$ICON_SRC" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$ICON_SRC" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$ICON_SRC" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
echo "icns built: $(stat -f %z "$APP/Contents/Resources/AppIcon.icns") bytes"

echo "== Installing Info.plist"
cp "$SRC_DIR/Info.plist" "$APP/Contents/Info.plist"

echo "== Compiling"
swiftc -O "$SRC_DIR/main.swift" -o "$APP/Contents/MacOS/MyApps"
chmod +x "$APP/Contents/MacOS/MyApps"

echo "== Ad-hoc codesigning"
codesign --force -s - "$APP"

echo "== Build complete: $APP"
