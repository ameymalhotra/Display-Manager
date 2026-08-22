#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="DisplayManager"
BUILD_DIR="$ROOT/DerivedData/Build/Products/Release/${APP_NAME}.app"
INSTALL_DIR="${1:-$HOME/Applications}"

echo "Building Display Manager..."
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

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/${APP_NAME}.app"
ditto "$BUILD_DIR" "$INSTALL_DIR/${APP_NAME}.app"
xattr -cr "$INSTALL_DIR/${APP_NAME}.app"
codesign --force --deep --sign - "$INSTALL_DIR/${APP_NAME}.app" >/dev/null 2>&1 || true

echo "Installed to $INSTALL_DIR/${APP_NAME}.app"
echo "Launch with: open \"$INSTALL_DIR/${APP_NAME}.app\""
