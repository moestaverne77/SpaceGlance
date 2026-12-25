#!/bin/sh
# Baut SpaceGlance.app (benötigt Xcode bzw. die Command Line Tools).
#
# Umgebungsvariablen (alle optional):
#   SIGN_IDENTITY  Signier-Identität, z. B. "Developer ID Application: Firma (TEAMID)".
#                  Ohne Angabe wird nur "ad hoc" signiert (läuft nur auf diesem Mac).
#   MIN_MACOS      Mindestversion von macOS (Standard 27.0).
#   NO_OPEN=1      App nach dem Bauen nicht starten.
set -e
cd "$(dirname "$0")"

APP=SpaceGlance.app
MIN_MACOS="${MIN_MACOS:-27.0}"
IDENTITY="${SIGN_IDENTITY:--}"

rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target "$(uname -m)-apple-macos$MIN_MACOS" -parse-as-library Sources/*.swift -o "$APP/Contents/MacOS/SpaceGlance"
iconutil -c icns Icon/Icon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $MIN_MACOS" "$APP/Contents/Info.plist"

if [ "$IDENTITY" = "-" ]; then
  echo "Signiere ad hoc (ohne Zertifikat) – nur für diesen Mac."
  codesign --force --entitlements SpaceGlance.entitlements --sign - "$APP"
else
  echo "Signiere mit: $IDENTITY"
  # Hardened Runtime + Zeitstempel sind Voraussetzung für die Notarisierung.
  codesign --force --options runtime --timestamp --entitlements SpaceGlance.entitlements --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

echo "Fertig: $(pwd)/$APP"
[ "${NO_OPEN:-0}" = 1 ] || open "$APP"
