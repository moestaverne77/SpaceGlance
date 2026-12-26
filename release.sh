#!/bin/sh
# Baut, signiert, notarisiert und verpackt SpaceGlance für die Weitergabe.
#
# Einmalig vorbereiten (siehe README, Abschnitt „Signieren und Notarisieren“):
#   1. Ein Zertifikat „Developer ID Application“ in der Schlüsselbundverwaltung.
#   2. Zugangsdaten für die Notarisierung hinterlegen:
#        xcrun notarytool store-credentials "sdflasher-notary" --apple-id <Apple-ID> --team-id <TEAMID>
#
# Aufruf:
#   SIGN_IDENTITY="Developer ID Application: Firma (TEAMID)" NOTARY_PROFILE=sdflasher-notary ./release.sh
# Zusätzlich als GitHub-Release hochladen: PUBLISH=1 davor setzen.
set -e
cd "$(dirname "$0")"

: "${SIGN_IDENTITY:?Bitte SIGN_IDENTITY setzen (Developer ID Application: …)}"
: "${NOTARY_PROFILE:?Bitte NOTARY_PROFILE setzen (Name aus notarytool store-credentials)}"

APPSTORE=0 NO_OPEN=1 ./build.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
ZIP="SpaceGlance-$VERSION.zip"

echo "Packe für die Notarisierung …"
ditto -c -k --keepParent SpaceGlance.app "$ZIP"

echo "Sende an Apple (das dauert meist einige Minuten) …"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" ${NOTARY_KEYCHAIN:+--keychain "$NOTARY_KEYCHAIN"} --wait

echo "Hefte das Notarisierungs-Ticket an …"
xcrun stapler staple SpaceGlance.app

echo "Packe die fertige App neu …"
rm -f "$ZIP"
ditto -c -k --keepParent SpaceGlance.app "$ZIP"

echo "Prüfe mit Gatekeeper …"
spctl --assess --type execute --verbose=2 SpaceGlance.app

shasum -a 256 "$ZIP" | tee "$ZIP.sha256"
echo "Fertig: $(pwd)/$ZIP"

# Optional: als GitHub-Release veröffentlichen (benötigt die GitHub-CLI "gh", Anmeldung mit "gh auth login").
#   PUBLISH=1 ./release.sh
if [ "${PUBLISH:-0}" = 1 ]; then
  TAG="v$VERSION"
  # "Was ist neu" im Update-Fenster: der Abschnitt dieser Version aus CHANGELOG.md
  NOTES=$(awk -v v="## $VERSION" '$0 == v {on=1; next} /^## / {on=0} on' CHANGELOG.md)
  : "${NOTES:?Kein Abschnitt für Version $VERSION in CHANGELOG.md}"
  if gh release view "$TAG" >/dev/null 2>&1; then
    echo "Release $TAG existiert schon – ersetze die Dateien …"
    gh release upload "$TAG" "$ZIP" "$ZIP.sha256" --clobber
    gh release edit "$TAG" --notes "$NOTES"
  else
    echo "Veröffentliche $TAG auf GitHub …"
    gh release create "$TAG" "$ZIP" "$ZIP.sha256" \
      --title "SpaceGlance $VERSION" \
      --notes "$NOTES"
  fi
fi
