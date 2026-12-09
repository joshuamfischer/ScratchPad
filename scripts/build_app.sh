#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ScratchPad"
VERSION="1.0.0"
BUILD_DIR="$PROJECT_DIR/dist"
FINAL_BUNDLE="$BUILD_DIR/$APP_NAME.app"

export CLANG_MODULE_CACHE_PATH="/tmp/scratchpad-swift-cache"
export TMPDIR="/tmp"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

SDK_PATH="$(xcrun --show-sdk-path)"
ARCH="$(uname -m)"

STAGE_DIR="$(mktemp -d /tmp/scratchpad-build.XXXXXX)"
trap 'rm -rf "$STAGE_DIR"' EXIT

APP_BUNDLE="$STAGE_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "1/4 Assembling bundle directories..."
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "2/4 Compiling native Swift/SwiftUI binary ($APP_NAME, $ARCH, macOS 14+)..."
swiftc \
  -wmo \
  -parse-as-library \
  -sdk "$SDK_PATH" \
  -target "${ARCH}-apple-macosx14.0" \
  -module-cache-path "$CLANG_MODULE_CACHE_PATH" \
  -Xcc "-fmodules-cache-path=$CLANG_MODULE_CACHE_PATH" \
  -framework AppKit \
  -framework SwiftUI \
  -framework Carbon \
  -framework Speech \
  -framework AVFoundation \
  -framework Security \
  -framework ServiceManagement \
  -framework UniformTypeIdentifiers \
  "$PROJECT_DIR"/Sources/ScratchPad/*.swift \
  "$PROJECT_DIR"/Sources/ScratchPad/Views/*.swift \
  -o "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Copy Google Apps Script template into bundle Resources
cp "$PROJECT_DIR/google-apps-script/Code.gs" "$RESOURCES_DIR/Code.gs"

echo "3/4 Generating standalone notecard AppIcon.icns..."
ICON_BIN="$STAGE_DIR/gen_icon"
clang -O2 -fobjc-arc -framework Foundation -framework CoreGraphics -framework ImageIO -framework UniformTypeIdentifiers "$PROJECT_DIR/scripts/generate_icon.m" -o "$ICON_BIN"
"$ICON_BIN" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>ScratchPad</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.scratchpad.desktop</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ScratchPad</string>
    <key>CFBundleDisplayName</key>
    <string>ScratchPad</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>ScratchPad uses your microphone to dictate notes directly onto your index card.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>ScratchPad uses macOS Speech Recognition to transcribe dictated notes into text.</string>
</dict>
</plist>
EOF

echo "4/4 Ad-hoc signing and copying to $FINAL_BUNDLE..."
xattr -cr "$APP_BUNDLE"
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

mkdir -p "$BUILD_DIR"
rm -rf "$FINAL_BUNDLE"
ditto "$APP_BUNDLE" "$FINAL_BUNDLE"

echo "Done! Built & signed: $FINAL_BUNDLE"
