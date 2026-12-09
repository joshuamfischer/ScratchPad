#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ScratchPad"
VERSION="1.0.0"
BUILD_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}.dmg"
ZIP_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}.zip"

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "App bundle not found; building first..."
  "$PROJECT_DIR/scripts/build_app.sh"
fi

STAGE_DIR="$(mktemp -d /tmp/scratchpad-dmg.XXXXXX)"
trap 'rm -rf "$STAGE_DIR"' EXIT

echo "1/2 Creating drag-to-Applications DMG..."
DMG_ROOT="$STAGE_DIR/dmg_root"
mkdir -p "$DMG_ROOT"
ditto "$APP_BUNDLE" "$DMG_ROOT/$APP_NAME.app"
ln -s /Applications "$DMG_ROOT/Applications"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

echo "2/2 Creating release ZIP archive..."
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "Packaged release artifacts:"
ls -lh "$DMG_PATH" "$ZIP_PATH"
