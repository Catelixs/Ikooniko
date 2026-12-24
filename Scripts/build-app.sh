#!/bin/zsh
# Builds Ikooniko.app with only the Command Line Tools (no Xcode required).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="0.1.0"
BUILD="1"

# For Apple Silicon and Intel when possible, otherwise only for this Mac.
UNIVERSAL=(--arch arm64 --arch x86_64)
if swift build -c release "${UNIVERSAL[@]}"; then
  BINARY="$(swift build -c release "${UNIVERSAL[@]}" --show-bin-path)/Ikooniko"
else
  echo "Universal build unavailable; building for this Mac only." >&2
  swift build -c release
  BINARY="$(swift build -c release --show-bin-path)/Ikooniko"
fi
echo "Architectures: $(lipo -archs "$BINARY")"

if [ ! -f Resources/AppIcon.icns ]; then
  mkdir -p .build/icon.iconset Resources
  swift Scripts/build-icon.swift .build/icon.iconset
  iconutil -c icns .build/icon.iconset -o Resources/AppIcon.icns
fi

# Put together outside the project: macOS adds file attributes to apps in
# Documents, which makes signing fail.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Ikooniko.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/Ikooniko"
strip -S -x "$APP/Contents/MacOS/Ikooniko"
cp Resources/AppIcon.icns docs/GUIDE.md docs/UITLEG.md "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Ikooniko</string>
  <key>CFBundleDisplayName</key><string>Ikooniko</string>
  <key>CFBundleIdentifier</key><string>io.github.catelixs.ikooniko</string>
  <key>CFBundleExecutable</key><string>Ikooniko</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>nl</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0, github.com/catelixs/Ikooniko</string>
  <key>UTExportedTypeDeclarations</key><array><dict>
    <key>UTTypeIdentifier</key><string>io.github.catelixs.ikooniko.pack</string>
    <key>UTTypeDescription</key><string>Ikooniko Pack</string>
    <key>UTTypeConformsTo</key><array><string>public.data</string></array>
    <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>iko</string></array></dict>
  </dict></array>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Ikooniko Pack</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Owner</string>
    <key>LSItemContentTypes</key><array><string>io.github.catelixs.ikooniko.pack</string></array>
  </dict></array>
  <key>NSServices</key><array><dict>
    <key>NSMenuItem</key><dict><key>default</key><string>Change Icon with Ikooniko</string></dict>
    <key>NSMessage</key><string>styleItems</string>
    <key>NSPortName</key><string>Ikooniko</string>
    <key>NSRequiredContext</key><dict/>
    <key>NSSendFileTypes</key><array><string>public.folder</string><string>com.apple.application-bundle</string></array>
  </dict></array>
  <key>NSAppleEventsUsageDescription</key><string>This lets Ikooniko close the Info window of Finder after you paste an icon.</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/nl.lproj"
echo '/* The texts in Info.plist are English. */' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
cat > "$APP/Contents/Resources/nl.lproj/InfoPlist.strings" << 'STRINGS'
"Ikooniko Pack" = "Ikooniko-pakket";
"NSAppleEventsUsageDescription" = "Zo kan Ikooniko het Info-venster van de Finder sluiten nadat je een icoon hebt geplakt.";
STRINGS

cat > "$APP/Contents/Resources/nl.lproj/ServicesMenu.strings" << 'STRINGS'
"Change Icon with Ikooniko" = "Icoon veranderen met Ikooniko";
STRINGS

xattr -cr "$APP"
# "runtime": no other program can put its own code in Ikooniko and use its permission to change apps.
# With an Apple Developer account: SIGN_IDENTITY="Developer ID Application: …"
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --entitlements Resources/Ikooniko.entitlements --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  # With the certificate of the family macOS sees every build as the same app, so it remembers the permission to change icons.
  # Without it (on another Mac, or on GitHub) everything still works, but macOS asks again after every build.
  OWN="$(security find-identity -p codesigning 2>/dev/null | awk '/"Catelixs Self-Signed"/ { print $2; exit }' || true)"
  codesign --force --options runtime --entitlements Resources/Ikooniko.entitlements --sign "${OWN:--}" "$APP"
fi
codesign --verify --strict "$APP"
if grep -rqaF "$HOME" "$APP"; then
  echo "Stopped: the app contains the path of your home folder." >&2
  exit 1
fi
# On the Mac of the maker this is a link to the app in Applications: then that one is replaced, so there is only one copy.
PLACE="$ROOT/Ikooniko.app"
if [ -L "$PLACE" ]; then PLACE="$(readlink "$PLACE")"; fi
rm -rf "$PLACE"
ditto "$APP" "$PLACE"
echo "Built $PLACE"
