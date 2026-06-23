#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$HOME/Applications/KimiNativeStatus.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
PLIST="$CONTENTS_DIR/Info.plist"
PKGINFO="$CONTENTS_DIR/PkgInfo"
SOURCE="$ROOT_DIR/Sources/KimiNativeStatus/main.m"
EXECUTABLE="$MACOS_DIR/KimiNativeStatus"

pkill -f "kimi_web_widget.py" > /dev/null 2>&1 || true
pkill -f "KimiNativeStatus" > /dev/null 2>&1 || true
pkill -f "KimiCodingPlan" > /dev/null 2>&1 || true

mkdir -p "$MACOS_DIR"

cat > "$PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>KimiNativeStatus</string>
    <key>CFBundleIdentifier</key>
    <string>local.kimi-native-status</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Kimi Coding Plan</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$PKGINFO"

/usr/bin/clang -fobjc-arc -Wno-deprecated-declarations "$SOURCE" -framework Cocoa -framework QuartzCore -o "$EXECUTABLE"
chmod +x "$EXECUTABLE"
xattr -cr "$APP_DIR" > /dev/null 2>&1 || true
/usr/bin/codesign --force --deep --sign - "$APP_DIR" > /dev/null 2>&1 || true
touch "$APP_DIR"

if ! open -g "$APP_DIR" > /dev/null 2>&1; then
    "$EXECUTABLE" > /private/tmp/kimi_native_status.log 2>&1 &
fi

echo "Kimi Coding Plan status item started."
