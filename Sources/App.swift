import SwiftUI

@main
struct SpaceGlanceApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("SpaceGlance", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 1000, minHeight: 500)
        }
        .defaultSize(width: 1200, height: 760)
        .commands { AppCommands(model: model) }

        Settings { SettingsView() }

        Window("SpaceGlance Hilfe", id: "help") { HelpView() }
            .windowResizability(.contentSize)
    }
}

struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        SidebarCommands()

        CommandGroup(after: .appInfo) {
            Button("Nach Updates suchen …") { Task { await UpdateChecker.shared.check(manual: true) } }
        }

        CommandGroup(replacing: .newItem) {
            Button("Ordner öffnen …") { openWindow(id: "main"); model.showFolderPicker = true }
                .keyboardShortcut("o")
            Button("Neu einlesen") { model.rescan() }
                .keyboardShortcut("r")
                .disabled(model.root == nil)
        }

        CommandGroup(after: .newItem) {
            Button("Aufräumen …") { openWindow(id: "main"); model.showCleanup = true }
                .keyboardShortcut("a", modifiers: [.command, .shift])
        }

        CommandMenu("Objekt") {
            Button("Übersicht") { model.previewURL = model.selection?.url }
                .keyboardShortcut("y")
                .disabled(model.selection == nil)
            Button("Im Finder zeigen") { if let node = model.selection { model.reveal(node) } }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(model.selection == nil)
            Button("Pfad kopieren") { if let node = model.selection { model.copyPath(node) } }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(model.selection == nil)
            Divider()
            Button("Vergrößern") { model.zoomIn() }
                .keyboardShortcut(.downArrow)
                .disabled(!model.canZoomIn)
            Button("Eine Ebene höher") { model.zoomOut() }
                .keyboardShortcut(.upArrow)
                .disabled(!model.canZoomOut)
            Divider()
            Button("In den Papierkorb legen …") { model.requestTrash(model.selection) }
                .keyboardShortcut(.delete)
                .disabled(!model.canTrash)
        }

        CommandGroup(replacing: .help) {
            Button("SpaceGlance Hilfe") { openWindow(id: "help") }
                .keyboardShortcut("?")
        }
    }
}

struct HelpView: View {
    var body: some View {
        Form {
            Section("Einlesen") {
                Text("Öffne ein Laufwerk oder einen Ordner. Jede Kachel ist eine Datei, ihre Fläche entspricht dem belegten Platz.")
            }
            Section("Ansehen") {
                Text("Ein Klick wählt eine Datei aus, die Leertaste zeigt in der Ordnerliste eine Vorschau, ein Doppelklick vergrößert den Ordner. Klicke rechts auf eine Dateiart, um sie hervorzuheben; die Esc-Taste hebt das wieder auf.")
            }
            Section("Aufräumen-Fenster") {
                Text("Zeigt Installationsdateien, Xcode-Zwischendaten, Caches, Protokolle und Geräte-Backups zum Abhaken sowie den Papierkorb.")
            }
            Section("Pakete") {
                Text("Apps, die Fotomediathek und virtuelle Maschinen erscheinen als ein Objekt. Über „Paketinhalt anzeigen“ im Kontextmenü kannst du hineinschauen; gelöscht wird darin nichts.")
            }
            Section("Aufräumen") {
                Text("Dateien werden in den Papierkorb gelegt und nicht sofort gelöscht. Der Platz wird erst frei, wenn du den Papierkorb leerst.")
            }
            Section("Festplattenvollzugriff") {
                Text("Aktiviere SpaceGlance unter Systemeinstellungen › Datenschutz & Sicherheit › Festplattenvollzugriff, damit alle Ordner mitgezählt werden.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 540)
    }
}
