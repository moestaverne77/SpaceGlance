import SwiftUI

struct HelpTopic: Identifiable {
    let id: Int
    let title: String
    let symbol: String
    let paragraphs: [String]

    /// Absätze mit nil fehlen in der jeweiligen Ausgabe.
    init(id: Int, title: String, symbol: String, paragraphs: [String?]) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.paragraphs = paragraphs.compactMap { $0 }
    }

    /// Gilt nicht für die Ausgabe im App Store.
    private static func full(_ text: String) -> String? { Distribution.isAppStore ? nil : text }
    /// Gilt nur für die Ausgabe im App Store.
    private static func store(_ text: String) -> String? { Distribution.isAppStore ? text : nil }

    static let all: [HelpTopic] = [
        HelpTopic(id: 0, title: String(localized: "Erste Schritte"), symbol: "play.circle", paragraphs: [
            String(localized: "Wähle auf der Startseite ein Laufwerk oder einen Ordner. Du kannst auch einen Ordner in das Fenster ziehen oder ⌘O drücken."),
            String(localized: "Mit ⌘N öffnest du weitere Fenster, zum Beispiel um zwei Ordner oder Laufwerke zu vergleichen."),
            String(localized: "Beim Einlesen eines ganzen Laufwerks zeigt ein Balken, wie weit SpaceGlance ungefähr ist."),
            String(localized: "Hat sich ein Ordner außerhalb von SpaceGlance geändert, wähle im Kontextmenü „Ordner neu einlesen“ (⇧⌘R). Das geht viel schneller, als alles neu einzulesen (⌘R)."),
            String(localized: "Die Summe liegt oft unter dem, was macOS als belegt meldet, etwa wegen Schnappschüssen und geschützter Ordner."),
            String(localized: "Ein Klick auf „Nicht eingelesen“ im Balken erklärt, was dort fehlt, zum Beispiel andere Volumes auf derselben Platte.")
        ]),
        HelpTopic(id: 1, title: String(localized: "Ansehen"), symbol: "square.grid.3x3.square", paragraphs: [
            String(localized: "Jede Kachel ist eine Datei oder ein Paket. Die Fläche entspricht dem belegten Platz, die Farbe der Dateiart."),
            String(localized: "Graue Flächen am Rand eines Ordners stehen für Dateien, die für eigene Kacheln zu klein sind."),
            String(localized: "Ein Klick wählt aus, ein Doppelklick vergrößert den Ordner. Mit ⌘↑ gehst du eine Ebene höher."),
            String(localized: "Der Balken unten links zeigt, wie voll das Volume ist. Löschbarer Speicher zählt dabei als verfügbar, wie in den Systemeinstellungen."),
            String(localized: "Oben wechselst du zwischen Kacheln (⌘1) und Spalten (⌘2). In den Spalten steht das Größte immer oben, und die Pfeiltasten führen durch die Ordner."),
            String(localized: "Ziehe an der Linie zwischen zwei Spalten, um die Breite zu ändern. Ein Doppelklick darauf zeigt die Namen ganz."),
            String(localized: "In Ordnerliste und Spalten zeigt die Leertaste eine Vorschau."),
            String(localized: "Klicke rechts auf eine Dateiart, um nur ihre Dateien zu sehen. Ein zweiter Klick oder die Esc-Taste zeigt wieder alles."),
            String(localized: "Bei Paketen wie der Fotomediathek erscheinen dabei die einzelnen Dateien darin.")
        ]),
        HelpTopic(id: 2, title: String(localized: "Löschen"), symbol: "trash", paragraphs: [
            String(localized: "Dateien werden in den Papierkorb gelegt und nicht sofort gelöscht. Der Platz wird erst frei, wenn du den Papierkorb leerst."),
            String(localized: "Einzelne Fotos löschst du im Kontextmenü mit „In Fotos löschen“. Das übernimmt die Fotos-App, damit deine Mediathek heil bleibt. Es geht nur mit Originalen der System-Fotomediathek."),
            full(String(localized: "Mit „In Fotos zeigen“ springst du zum Bild in der Fotos-App. Mit iCloud-Fotos verschwindet ein gelöschtes Foto auf allen deinen Geräten.")),
            full(String(localized: "Gehören Dateien dem Administrator, übernimmt der Finder und fragt nach deinem Passwort. SpaceGlance sieht es nie."))
        ]),
        HelpTopic(id: 3, title: String(localized: "Aufräumen"), symbol: "sparkles", paragraphs: [
            String(localized: "Das Fenster „Aufräumen“ (⇧⌘A) zeigt Installationsdateien, Xcode-Zwischendaten, Caches, Protokolle und Geräte-Backups. Nichts ist vorausgewählt."),
            full(String(localized: "Lokale Time-Machine-Schnappschüsse belegen Platz, der in keinem Ordner erscheint. Du kannst sie dort endgültig löschen.")),
            full(String(localized: "Dort kannst du auch den Papierkorb leeren. Das lässt sich nicht widerrufen.")),
            full(String(localized: "Unten steht, wie viel in Fotos unter „Zuletzt gelöscht“ noch Platz belegt. Leeren kannst du das Album nur in Fotos selbst."))
        ]),
        HelpTopic(id: 4, title: String(localized: "Dubletten"), symbol: "doc.on.doc", paragraphs: [
            String(localized: "Das Fenster „Dubletten“ (⇧⌘D) findet Dateien mit genau gleichem Inhalt, auch wenn sie anders heißen. Durchsucht wird, was du zuletzt eingelesen hast."),
            String(localized: "Nichts ist vorausgewählt, und von jeder Gruppe bleibt mindestens eine Datei erhalten. Die anderen kommen in den Papierkorb."),
            String(localized: "Bei Ordnern, die mit iCloud oder anderen Diensten abgeglichen werden, verschwindet eine gelöschte Datei auch auf deinen anderen Geräten."),
            String(localized: "Doppelte Fotos in der Mediathek findet die Fotos-App selbst im Album „Duplikate“.")
        ]),
        HelpTopic(id: 5, title: String(localized: "Apps entfernen"), symbol: "app.badge.checkmark", paragraphs: [
            String(localized: "Legst du eine App in den Papierkorb, zeigt SpaceGlance ihre zugehörigen Dateien zum Abhaken."),
            String(localized: "Vorausgewählt ist nur, was eindeutig zur App gehört. Treffer mit gleichem Namen oder vom selben Hersteller prüfe bitte selbst.")
        ]),
        HelpTopic(id: 6, title: String(localized: "Pakete"), symbol: "shippingbox", paragraphs: [
            String(localized: "Apps, die Fotomediathek und virtuelle Maschinen erscheinen als ein Objekt."),
            String(localized: "Über „Paketinhalt anzeigen“ im Kontextmenü kannst du hineinschauen. Gelöscht wird darin nichts.")
        ]),
        HelpTopic(id: 7, title: String(localized: "Berechtigungen"), symbol: "lock", paragraphs: [
            store(String(localized: "SpaceGlance liest nur Ordner und Laufwerke, die du freigibst, und merkt sich die Freigabe.")),
            String(localized: "Aktiviere SpaceGlance unter Systemeinstellungen › Datenschutz & Sicherheit › Festplattenvollzugriff, damit alle Ordner mitgezählt werden."),
            full(String(localized: "Beim ersten Löschen mit Administratorrechten fragt macOS, ob SpaceGlance den Finder steuern darf.")),
            full(String(localized: "Für „In Fotos zeigen“ und „In Fotos löschen“ fragt macOS beim ersten Mal, ob SpaceGlance Fotos steuern und auf deine Fotos zugreifen darf."))
        ]),
        HelpTopic(id: 8, title: String(localized: "Updates und Sprache"), symbol: "gearshape", paragraphs: [
            full(String(localized: "In den Einstellungen (⌘,) wählst du die Sprache und ob SpaceGlance automatisch nach Updates sucht, beim Start und danach alle sechs Stunden.")),
            store(String(localized: "In den Einstellungen (⌘,) wählst du die Sprache. Updates kommen über den App Store.")),
            full(String(localized: "Eine neue Version installiert SpaceGlance erst nach deiner Bestätigung und nur, wenn Signatur und Notarisierung stimmen."))
        ])
    ]
}

struct HelpView: View {
    @State private var selection: Int? = 0

    var body: some View {
        NavigationSplitView {
            List(HelpTopic.all, selection: $selection) { topic in
                Label(topic.title, systemImage: topic.symbol).tag(topic.id)
            }
            .navigationSplitViewColumnWidth(200)
        } detail: {
            let topic = HelpTopic.all[selection ?? 0]
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(topic.title).font(.title2.bold())
                    ForEach(topic.paragraphs, id: \.self) { Text($0) }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            #if !APPSTORE
            .safeAreaInset(edge: .bottom) { SupportCard().padding(16).background(.background) }
            #endif
        }
        .frame(width: 680, height: 440)
    }
}
