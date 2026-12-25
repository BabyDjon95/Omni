#!/bin/bash
# Release-сборка Omni: Developer ID + notarization + DMG.
# Требует Apple Developer аккаунт и установленный Developer ID Application сертификат.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${DEVELOPER_ID_APPLICATION:?Set DEVELOPER_ID_APPLICATION (e.g. 'Developer ID Application: Name (TEAMID)')}"
: "${APPLE_ID:?Set APPLE_ID}"
: "${APP_SPECIFIC_PASSWORD:?Set APP_SPECIFIC_PASSWORD (app-specific password)}"
: "${TEAM_ID:?Set TEAM_ID}"
: "${SPARKLE_FEED_URL:?Set SPARKLE_FEED_URL (https://.../appcast.xml)}"
: "${SPARKLE_PUBLIC_KEY:?Set SPARKLE_PUBLIC_KEY (from Sparkle generate_keys)}"

echo "==> Building release bundle"
RELEASE=1 NO_OPEN=1 \
  DEVELOPER_ID_APPLICATION="$DEVELOPER_ID_APPLICATION" \
  SPARKLE_FEED_URL="$SPARKLE_FEED_URL" \
  SPARKLE_PUBLIC_KEY="$SPARKLE_PUBLIC_KEY" \
  ./build.sh

APP="build/Omni.app"
ZIP="build/Omni.zip"
DMG="build/Omni.dmg"

echo "==> Creating notarization archive"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Submitting to notarytool"
xcrun notarytool submit "$ZIP" \
  --apple-id "$APPLE_ID" \
  --password "$APP_SPECIFIC_PASSWORD" \
  --team-id "$TEAM_ID" \
  --wait

echo "==> Stapling app"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"

echo "==> Creating DMG"
rm -f "$DMG"
hdiutil create -volname "Omni" -srcfolder "$APP" -ov -format UDZO "$DMG"

echo "==> Notarizing DMG"
xcrun notarytool submit "$DMG" \
  --apple-id "$APPLE_ID" \
  --password "$APP_SPECIFIC_PASSWORD" \
  --team-id "$TEAM_ID" \
  --wait
xcrun stapler staple "$DMG"

echo "==> Verifying"
codesign --verify --deep --strict --verbose=2 "$APP"
spctl --assess --type execute --verbose=4 "$APP" || true

echo "Release artifacts:"
echo "  $ZIP"
echo "  $DMG"
echo "Next: run Sparkle generate_appcast on a folder with $ZIP and upload appcast.xml + zip to your feed."
