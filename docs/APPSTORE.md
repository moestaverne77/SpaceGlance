# App-Store-Ausgabe (Test)

Derselbe Code, gebaut mit `APPSTORE=1 ./build.sh`. Das Ergebnis heißt `SpaceGlance-AppStore.app`, läuft in der Sandbox und hat eine eigene Kennung (`eu.moestaverne.spaceglance.appstore`), damit es neben der GitHub-Ausgabe laufen kann. Im Code trennt die Bedingung `APPSTORE` beziehungsweise `Distribution.isAppStore`.

## Was fehlt und warum
- Eigene Updates: übernimmt der App Store.
- Spendenknopf: externe Spendenlinks sind dort heikel.
- Lokale Schnappschüsse, „Papierkorb leeren“ und Löschen mit Administratorrechten: brauchen `tmutil` oder die Steuerung des Finders.
- „In Fotos zeigen“ und die Größe von „Zuletzt gelöscht“: brauchen die Steuerung von Fotos beziehungsweise dessen interne Datenbank.
- Andere Volumes unter „Nicht eingelesen“: braucht `diskutil`.

## Zugriff
Jeder Ordner muss einmal freigegeben werden. SpaceGlance merkt sich das. Aufräumen und die zugehörigen Dateien von Apps brauchen den Benutzerordner.

## Offen vor dem Einreichen
- Endgültige Kennung festlegen
- Zertifikate „Apple Distribution“ und „Mac Installer Distribution“, Bereitstellungsprofil, Paket mit `productbuild`
- Eintrag in App Store Connect mit Beschreibung, Bildschirmfotos und Datenschutzangaben
