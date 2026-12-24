#!/bin/zsh
# Makes dist/Ikooniko.dmg: open it and drag Ikooniko to Applications.
#
# Optional, with an Apple Developer account, so the app opens without a warning:
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="…" ./Scripts/make-dmg.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/Scripts/build-app.sh"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$ROOT/Ikooniko.app/" "$STAGE/Ikooniko.app"
xattr -cr "$STAGE/Ikooniko.app"
codesign --verify --deep --strict "$STAGE/Ikooniko.app"
# The updater only takes versions with the certificate of the maker, so a release with another one would reach nobody.
LEAF="$(sed -n 's/.*certificate leaf = H\\"\([0-9a-f]*\)\\".*/\1/p' "$ROOT/Sources/Ikooniko/Updater.swift" | head -1)"
if [ -z "$LEAF" ] || ! codesign --verify -R="certificate leaf = H\"$LEAF\"" "$STAGE/Ikooniko.app" 2>/dev/null; then
  echo "Note: not signed with the certificate of the maker. Fine for yourself, but Ikooniko will not take this as an update." >&2
fi
ln -s /Applications "$STAGE/Applications"

# The window shows how to install and how to open the app the first time:
# Ikooniko is free, so Apple has not checked it and macOS shows a warning.
mkdir "$STAGE/.background"
swift "$ROOT/Scripts/build-dmg-background.swift" "$STAGE/bg1.png" 1
swift "$ROOT/Scripts/build-dmg-background.swift" "$STAGE/bg2.png" 2
tiffutil -cathidpicheck "$STAGE/bg1.png" "$STAGE/bg2.png" -out "$STAGE/.background/background.tiff" 2>/dev/null
rm "$STAGE/bg1.png" "$STAGE/bg2.png"

# The name has no version number, so one download link always gives the newest.
DMG="$ROOT/dist/Ikooniko.dmg"
mkdir -p "$ROOT/dist"
rm -f "$DMG"
RW="$STAGE.rw.dmg"
MOUNT="$(mktemp -d)"
trap 'hdiutil detach "$MOUNT" -force -quiet 2>/dev/null || true; rm -rf "$STAGE" "$RW" "$MOUNT"' EXIT
hdiutil create -volname "Ikooniko" -srcfolder "$STAGE" -fs HFS+ -format UDRW -quiet "$RW"
hdiutil attach "$RW" -readwrite -noverify -noautoopen -nobrowse -quiet -mountpoint "$MOUNT"
# Finder lays out the window (needs permission to control Finder once).
osascript <<OSA
tell application "Finder"
  set d to (POSIX file "$MOUNT" as alias)
  open d
  set w to container window of d
  set current view of w to icon view
  set toolbar visible of w to false
  set statusbar visible of w to false
  set bounds of w to {200, 120, 840, 628}
  set o to icon view options of w
  set arrangement of o to not arranged
  set icon size of o to 112
  set text size of o to 13
  set background picture of o to file ".background:background.tiff" of d
  set position of item "Ikooniko.app" of d to {180, 150}
  set position of item "Applications" of d to {460, 150}
  update d without registering applications
  delay 1
  close w
end tell
OSA
sync
hdiutil detach "$MOUNT" -quiet
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -quiet -o "$DMG"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi
(cd "$ROOT/dist" && shasum -a 256 Ikooniko.dmg > Ikooniko.dmg.sha256)
echo "Created $DMG"
