# SpaceGlance

*See at a glance what is filling up your Mac: treemap, folder list, file types, clean-up and app removal. German and English. [Download](https://github.com/moestaverne77/SpaceGlance/releases/latest) · [Manual](docs/Help.md)*

Zeigt auf einen Blick, was auf deinem Mac Speicherplatz belegt: als Kachelansicht, Ordnerliste und Übersicht nach Dateiarten.

![Kachelansicht, Ordnerliste und Dateiarten](docs/uebersicht.png)

## Herunterladen

**[Neueste Version herunterladen](https://github.com/moestaverne77/SpaceGlance/releases/latest)**, ZIP entpacken und `SpaceGlance.app` in den Ordner *Programme* ziehen. Die App ist signiert und von Apple notarisiert.

Voraussetzung: macOS 27.

Für ein vollständiges Ergebnis braucht SpaceGlance den **Festplattenvollzugriff** (*Systemeinstellungen › Datenschutz & Sicherheit*). Die App liest dafür Namen und Größen der Dateien und überträgt nichts davon. Einzige Netzwerkverbindung ist die Updatesuche auf GitHub, die du in den Einstellungen abschalten kannst.

## Bilder

| App entfernen | Einlesen |
| --- | --- |
| ![Zugehörige Dateien beim Löschen einer App](docs/app-entfernen.png) | ![Fortschritt beim Einlesen](docs/einlesen.png) |

**[Anleitung](docs/Hilfe.md)** · **[Versionsverlauf](CHANGELOG.md)**

## Funktionen

- Laufwerk oder Ordner einlesen (auch per Drag & Drop)
- Kachelansicht (Squarified Treemap), Doppelklick vergrößert
- Ordnerliste nach Größe, mit der Kachelansicht verknüpft
- Aufräumen: Installationsdateien, Xcode-Daten, Caches, Protokolle, Geräte-Backups, lokale Time-Machine-Schnappschüsse und Papierkorb
- Updates direkt in der App installieren (Suche abschaltbar)
- Deutsch und Englisch, nach Systemsprache oder in den Einstellungen gewählt
- Beim Löschen einer App: zugehörige Dateien anzeigen und mit entfernen
- Pakete (Apps, Fotomediathek …) als ein Objekt, Inhalt auf Wunsch und vor dem Löschen geschützt
- Dateiarten mit Farben und Hervorhebung
- Übersicht (Quick Look), im Finder zeigen, Pfad kopieren, in den Papierkorb legen

## Bauen

```bash
./build.sh
```

## Signieren, notarisieren, veröffentlichen

```bash
SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=profilname PUBLISH=1 ./release.sh
```

`PUBLISH=1` legt ein GitHub-Release an und braucht die angemeldete GitHub-CLI `gh`.

## Lizenz

[MIT](LICENSE). Eigenständige Neuentwicklung ohne fremden Code und ohne fremde Grafiken.
