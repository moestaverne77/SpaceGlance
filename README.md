# SpaceGlance

*See at a glance what is filling up your Mac: treemap, folder list, file types, clean-up, duplicates, app removal and Photos support. German and English. [Download](https://github.com/moestaverne77/SpaceGlance/releases/latest) · [Manual](docs/Help.md)*

Zeigt auf einen Blick, was auf deinem Mac Speicherplatz belegt: als Kachelansicht, Ordnerliste und Übersicht nach Dateiarten.

![Kachelansicht, Ordnerliste und Dateiarten](docs/uebersicht.png)

## Herunterladen

**[Neueste Version herunterladen](https://github.com/moestaverne77/SpaceGlance/releases/latest)**, ZIP entpacken und `SpaceGlance.app` in den Ordner *Programme* ziehen. Die App ist signiert und von Apple notarisiert.

Gefällt dir SpaceGlance? [Spendiere gern einen Kaffee über PayPal](https://paypal.me/moestaverne) ☕️ – die App bleibt kostenlos.

Voraussetzung: macOS 27.

Für ein vollständiges Ergebnis braucht SpaceGlance den **Festplattenvollzugriff** (*Systemeinstellungen › Datenschutz & Sicherheit*). Die App liest dafür Namen und Größen der Dateien und überträgt nichts davon. Ins Netz geht SpaceGlance nur, um auf GitHub nach Updates zu suchen und sie nach deiner Bestätigung zu laden. Die automatische Suche kannst du in den Einstellungen abschalten.

Für die Anzeige von „Zuletzt gelöscht“ liest SpaceGlance eine kurzlebige Kopie der Fotos-Datenbank. Den Zugriff auf deine Fotos erfragt macOS erst, wenn du ein Foto löschen willst.

## Funktionen

### Sehen, was Platz belegt

- **Kachelansicht:** Jede Kachel ist eine Datei oder ein Paket, ihre Fläche entspricht dem belegten Platz. Ein Doppelklick vergrößert den Ordner.
- **Spaltenansicht (⌘2):** Ordner nebeneinander wie im Finder, das Größte immer oben. So kommst du Schritt für Schritt zu den Platzfressern.
- **Ordnerliste:** Alle Ordner nach Größe sortiert und mit der Kachelansicht verknüpft.
- **Dateiarten:** Größe und Anzahl je Dateiart. Ein Klick zeigt nur ihre Dateien, vergrößert auf die ganze Fläche. Bei Paketen wie der Fotomediathek erscheinen die einzelnen Dateien darin.
- **Speicherbalken:** Zeigt unten links, wie voll das Volume ist und welche Dateiarten es füllen. Löschbarer Speicher zählt als verfügbar, wie in den Systemeinstellungen.
- **Pakete als ein Objekt:** Apps, Fotomediathek und virtuelle Maschinen erscheinen als Ganzes. Ihr Inhalt lässt sich ansehen, ist aber vor dem Löschen geschützt.
- **Ehrlich gezählt:** Mehrfach verknüpfte Dateien und APFS-Kopien zählen nur einmal.

Ganze Laufwerke oder einzelne Ordner lassen sich einlesen, auch per Drag & Drop. Mehrere Fenster (⌘N) zeigen verschiedene Ordner oder Volumes nebeneinander. Die Leertaste zeigt in Ordnerliste und Spalten eine Vorschau. Nach Änderungen genügt es, einen einzelnen Ordner neu einzulesen (⇧⌘R).

![Spaltenansicht, in jeder Spalte das Größte oben](docs/spalten.png)

### Aufräumen

![Aufräumen-Fenster mit Xcode-Zwischendaten und Caches](docs/aufraeumen.png)

Das Fenster *Aufräumen* (⇧⌘A) sammelt typische Platzfresser. Nichts ist vorausgewählt.

- **Lokale Time-Machine-Schnappschüsse:** Sie belegen Platz, der in keinem Ordner erscheint. SpaceGlance listet sie auf und löscht sie nach Rückfrage.
- **Installationsdateien:** DMG, PKG, ISO und XIP in *Downloads* und auf dem Schreibtisch sowie macOS-Installationsprogramme.
- **Xcode-Zwischendaten, Caches und Protokolle**
- **iPhone- und iPad-Backups**
- **Papierkorb:** Größe ansehen und leeren.
- **Zuletzt gelöscht in Fotos:** Zeigt, wie viel dort noch Platz belegt, und öffnet die Mediathek.

### Dubletten finden

![Dubletten-Fenster mit Gruppen gleicher Dateien](docs/dubletten.png)

Das Fenster *Dubletten* (⇧⌘D) findet Dateien ab 1 MB mit genau gleichem Inhalt, auch wenn sie anders heißen. Die Gruppen mit der größten Einsparung stehen oben. Nichts ist vorausgewählt, und von jeder Gruppe bleibt mindestens eine Datei erhalten. Programme, Systemordner, versteckte Ordner und Pakete werden nicht durchsucht.

### Apps vollständig entfernen

![Zugehörige Dateien beim Löschen einer App](docs/app-entfernen.png)

Beim Löschen einer App zeigt SpaceGlance ihre Einstellungen, Caches, Container und Absturzberichte. Vorausgewählt ist nur, was eindeutig zur App gehört. Unsichere Treffer sind gekennzeichnet.

### Sicher löschen

- Dateien kommen in den Papierkorb und werden nicht sofort gelöscht. Endgültig sind nur das Leeren des Papierkorbs und das Löschen von Schnappschüssen, beides mit Rückfrage.
- Einzelne Fotos zeigt oder löscht SpaceGlance über die Fotos-App. Die Mediathek bleibt dabei heil.
- Sind Administratorrechte nötig, fragt macOS nach dem Passwort. SpaceGlance sieht es nie.

### Updates und Sprache

- Neue Versionen zeigen, was neu ist, und werden nach deiner Bestätigung direkt in der App installiert. Vorher prüft SpaceGlance Signatur und Notarisierung.
- Deutsch und Englisch, nach Systemsprache oder in den Einstellungen gewählt.

**[Ausführliche Anleitung](docs/Hilfe.md)** · **[Versionsverlauf](CHANGELOG.md)**

## Unterstützen

SpaceGlance ist kostenlos, der Quellcode ist einsehbar. Wenn es dir gefällt, spendiere gern einen Kaffee über [PayPal](https://paypal.me/moestaverne) – in der App unter *Hilfe › SpaceGlance unterstützen* und über den Sponsor-Button oben im Repository.

## Features in English

- **See what uses space:** treemap, columns with the largest items first (⌘2), folder list sorted by size, file types with colors, and a storage bar for the whole volume.
- **Clean Up (⇧⌘A):** local Time Machine snapshots, installer files, Xcode build data, caches, logs, device backups, and the Trash. Nothing is preselected.
- **Find duplicates (⇧⌘D):** files with exactly the same content, even if renamed. At least one file per group is always kept.
- **Remove apps completely:** lists related settings, caches, containers, and crash reports. Only clear matches are preselected.
- **Safe by design:** files go to the Trash, and package contents are protected from deletion.
- **Photos:** show or delete single items through the Photos app, and see how much is in Recently Deleted.
- **File type filter:** click a file type to see only its files, enlarged with a smooth transition.
- **In-app updates:** see what's new and install after confirming. Signature and notarization are verified first.

SpaceGlance is free, and its source code is available to view. If you like it, [buy me a coffee via PayPal](https://paypal.me/moestaverne) ☕️

**[Manual](docs/Help.md)** · Requires macOS 27.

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

[MIT-Lizenz mit Commons Clause](LICENSE): Du darfst den Code ansehen, nutzen, ändern und weitergeben, aber SpaceGlance oder ein im Wesentlichen darauf beruhendes Produkt nicht verkaufen. Bis zum 26.12.2026 veröffentlichte Versionen stehen weiterhin unter der reinen MIT-Lizenz.

*License: MIT with Commons Clause. You may view, use, modify and share the code, but you may not sell SpaceGlance or a product substantially based on it.*

Eigenständige Neuentwicklung ohne fremden Code und ohne fremde Grafiken.
