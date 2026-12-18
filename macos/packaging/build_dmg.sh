#!/usr/bin/env bash
set -euo pipefail

APP_PATH="$(find build/macos/Build/Products/Release -maxdepth 1 -name '*.app' | head -n 1)"
if [ -z "$APP_PATH" ]; then
  echo "Error: No .app bundle found under build/macos/Build/Products/Release" >&2
  exit 1
fi

OUT_DMG="${1:-dist/krishnaniti-desktop-macos.dmg}"
mkdir -p "$(dirname "$OUT_DMG")"

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

# Keep built .app bundle intact so codesign & Release.entitlements stay valid.
cp -R "$APP_PATH" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "Krishnaniti" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

