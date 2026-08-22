#!/bin/bash
# Builds a release .app and packages DisplayManager.dmg for GitHub Releases.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DisplayManager"
VERSION="${1:-1.0.0}"
BUILD_DIR="$ROOT/DerivedData/Build/Products/Release/${APP_NAME}.app"
STAGING="$ROOT/build/dmg-staging"
DMG_OUT="$ROOT/build/DisplayManager-${VERSION}.dmg"

echo "Building Display Manager ${VERSION}..."
cd "$ROOT"
xcodebuild \
  -project DisplayManager.xcodeproj \
  -scheme DisplayManager \
  -configuration Release \
  -derivedDataPath ./DerivedData \
  build \
  | xcpretty 2>/dev/null || true

if [[ ! -d "$BUILD_DIR" ]]; then
  echo "Build failed — app not found at $BUILD_DIR" >&2
  exit 1
fi

xattr -cr "$BUILD_DIR"
codesign --force --deep --sign - "$BUILD_DIR" >/dev/null 2>&1 || true

rm -rf "$STAGING"
mkdir -p "$STAGING"
ditto "$BUILD_DIR" "$STAGING/${APP_NAME}.app"
ln -s /Applications "$STAGING/Applications"

rm -f "$DMG_OUT"
mkdir -p "$(dirname "$DMG_OUT")"
hdiutil create \
  -volname "Display Manager" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG_OUT" >/dev/null

echo "Created $DMG_OUT"
echo "Upload this file to GitHub Releases."
