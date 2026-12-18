#!/usr/bin/env bash
set -euo pipefail

APP_PATH=""
for candidate in build/macos/Build/Products/Release/*.app; do
  if [ -d "$candidate" ]; then
    APP_PATH="$candidate"
    break
  fi
done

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

for attempt in 1 2 3; do
  if hdiutil create \
    -volname "Krishnaniti" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$OUT_DMG"; then
    exit 0
  fi
  echo "hdiutil attempt $attempt failed, retrying..."
  sleep 3
done

echo "Error: hdiutil create failed after 3 attempts" >&2
exit 1
