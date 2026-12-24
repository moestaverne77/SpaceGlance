# SpaceGlance

Zeigt auf einen Blick, was auf deinem Mac Speicherplatz belegt: als Kachelansicht, Ordnerliste und Übersicht nach Dateiarten.

Voraussetzung: macOS 27.

## Funktionen

- Laufwerk oder Ordner einlesen (auch per Drag & Drop)
- Kachelansicht (Squarified Treemap), Doppelklick vergrößert
- Ordnerliste nach Größe, mit der Kachelansicht verknüpft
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
