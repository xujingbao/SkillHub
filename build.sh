#!/usr/bin/env bash
set -euo pipefail

APP_NAME="SkillHub"
VERSION="${VERSION:-0.1.1}"
BUILD_NUM="${BUILD_NUM:-2}"
ICON_NAME="AppIconGoldV3"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
ICONSET_DIR="$BUILD_DIR/$ICON_NAME.iconset"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"
ZIP_OUT="$BUILD_DIR/${APP_NAME}-${VERSION}-macOS.zip"

rm -rf "$APP_BUNDLE" "$ICONSET_DIR" "$ZIP_OUT"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "Generating $ICON_NAME.icns..."
swift "$ROOT_DIR/make-icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/$ICON_NAME.icns"

if [ -d "$ROOT_DIR/Resources/AgentLogos" ]; then
  cp "$ROOT_DIR/Resources/AgentLogos/"*.png "$RESOURCES_DIR/"
  cp "$ROOT_DIR/Resources/AgentLogos/AgentLogos-LICENSE.txt" "$RESOURCES_DIR/"
fi

echo "Compiling $APP_NAME $VERSION..."
swiftc \
  -O \
  -parse-as-library \
  -target arm64-apple-macosx14.0 \
  -framework SwiftUI \
  -framework AppKit \
  "$ROOT_DIR"/Sources/*.swift \
  -o "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>SkillHub</string>
    <key>CFBundleIdentifier</key>
    <string>com.uecstudio.skillhub</string>
    <key>CFBundleName</key>
    <string>SkillHub</string>
    <key>CFBundleDisplayName</key>
    <string>SkillHub</string>
    <key>CFBundleIconFile</key>
    <string>${ICON_NAME}</string>
    <key>CFBundleIconName</key>
    <string>${ICON_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 UEC Studio</string>
</dict>
</plist>
EOF

echo "Signing $APP_NAME.app (ad-hoc)..."
find "$APP_BUNDLE" -name '._*' -delete 2>/dev/null || true
dot_clean -m "$APP_BUNDLE" 2>/dev/null || true
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Packaging $ZIP_OUT..."
COPYFILE_DISABLE=1 ditto -c -k --norsrc --keepParent "$APP_BUNDLE" "$ZIP_OUT"

echo "Built: $APP_BUNDLE"
echo "Zip:   $ZIP_OUT"
