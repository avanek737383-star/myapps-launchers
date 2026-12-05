#!/bin/bash
# Build the Folder Shortcuts launcher from the scoped variant source
# (main-folders.swift). Mirrors build-launcher.sh, except the icon source
# PNG and the iconset live in a durable icons/ dir (never /tmp), per the
# Dec 3 lesson that /tmp icon paths broke a build.
set -e

NAME="Folder Shortcuts"
SLUG="folder-shortcuts"
SRC_DIR="$HOME/Documents/AI Projects/MyApps"
APP="$HOME/Applications/$NAME.app"
ICON_DIR="$SRC_DIR/icons"
ICON_SRC="$ICON_DIR/folder-shortcuts-icon.png"
ICONSET="$ICON_DIR/folder-shortcuts.iconset"

echo "== Preparing icon source (webp -> png, durable location)"
mkdir -p "$ICON_DIR"
sips -s format png /tmp/folder-shortcuts-icon.webp --out "$ICON_SRC" >/dev/null
echo "icon png: $(stat -f %z "$ICON_SRC") bytes"

echo "== Preparing bundle structure: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "== Building AppIcon.icns from $ICON_SRC"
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

echo "== Writing Info.plist"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>$NAME</string>
	<key>CFBundleDisplayName</key>
	<string>$NAME</string>
	<key>CFBundleIdentifier</key>
	<string>com.andrewvanek.$SLUG</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleExecutable</key>
	<string>$NAME</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>LSMinimumSystemVersion</key>
	<string>13.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
</dict>
</plist>
EOF

echo "== Compiling main-folders.swift"
swiftc -O "$SRC_DIR/main-folders.swift" -o "$APP/Contents/MacOS/$NAME"
chmod +x "$APP/Contents/MacOS/$NAME"

echo "== Ad-hoc codesigning"
codesign --force -s - "$APP"

echo "== Build complete: $APP"
