#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release

APP_DIR="$ROOT/build/Teleport.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS" "$RESOURCES"
cp ".build/release/Teleport" "$MACOS/Teleport"
cp "Resources/AppIcon.icns" "$RESOURCES/AppIcon.icns"

DEVELOPER_DIR="$(/usr/bin/xcode-select -p 2>/dev/null || true)"
if [[ "$DEVELOPER_DIR" == */Contents/Developer ]]; then
  XCODE_CONTENTS="${DEVELOPER_DIR%/Developer}"
  /usr/bin/install_name_tool -add_rpath "$XCODE_CONTENTS" "$MACOS/Teleport"
  /usr/bin/install_name_tool -add_rpath "$XCODE_CONTENTS/SharedFrameworks" "$MACOS/Teleport"
fi

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>Teleport</string>
  <key>CFBundleIdentifier</key>
  <string>local.Teleport</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIconName</key>
  <string>AppIcon</string>
  <key>CFBundleName</key>
  <string>Teleport</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "$APP_DIR"
