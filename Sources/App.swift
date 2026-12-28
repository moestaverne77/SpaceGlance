import SwiftUI

@main
struct SpaceGlanceApp: App {
    var body: some Scene {
        WindowGroup("SpaceGlance", id: "main") { MainWindow() }
        .defaultSize(width: 1200, height: 760)
        .commands { AppCommands() }

        Settings { SettingsView() }

        Window("SpaceGlance Hilfe", id: "help") { HelpView() }
            .windowResizability(.contentSize)

        Window("Aufräumen", id: "cleanup") { CleanupWindow() }
            .defaultSize(width: 760, height: 600)
            .windowResizability(.contentMinSize)

        WindowGroup("Dubletten", id: "duplicates", for: UUID.self) { DuplicatesWindow(id: $0.wrappedValue) }
            .defaultSize(width: 820, height: 620)
            // Nach einem Neustart gibt es das zugehörige Hauptfenster nicht mehr.
            .restorationBehavior(.disabled)
            .windowResizability(.contentMinSize)

        #if !APPSTORE
        Window("Software-Update", id: "update") { UpdateView() }
            .windowResizability(.contentSize)
        #endif
    }
}

struct AppCommands: Commands {
    /// Das Modell des vorderen Hauptfensters. nil, wenn keines vorn ist.
    @FocusedValue(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    private func shows(_ mode: ViewMode) -> Binding<Bool> {
        Binding(get: { model?.viewMode == mode }, set: { _ in model?.viewMode = mode })
    }

    var body: some Commands {
        SidebarCommands()

        CommandGroup(before: .sidebar) {
            Toggle("Als Kacheln", isOn: shows(.tiles))
                .keyboardShortcut("1")
                .disabled(model == nil)
            Toggle("Als Spalten", isOn: shows(.columns))
                .keyboardShortcut("2")
                .disabled(model == nil)
            Divider()
        }

        #if !APPSTORE
        CommandGroup(after: .appInfo) {
            Button("Nach Updates suchen …") {
                // Das Ergebnis der Suche erscheint in einem Hauptfenster.
                if model == nil { openWindow(id: "main") }
                Task {
                    await UpdateChecker.shared.check(manual: true)
                    if UpdateChecker.shared.available != nil { openWindow(id: "update") }
                }
            }
        }
        #endif

        CommandGroup(replacing: .newItem) {
            Button("Neues Fenster") { openWindow(id: "main") }
                .keyboardShortcut("n")
            Button("Ordner öffnen …") {
                // Ein neues Fenster zeigt die Startseite mit derselben Auswahl.
                if let model { model.showFolderPicker = true } else { openWindow(id: "main") }
            }
                .keyboardShortcut("o")
            Button("Ordner neu einlesen") { if let model { model.refresh(model.selection) } }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model?.canRefresh != true)
            Button("Alles neu einlesen") { model?.rescan() }
                .keyboardShortcut("r")
                .disabled(model?.root == nil)
        }

        CommandGroup(after: .newItem) {
            Button("Aufräumen …") { openWindow(id: "cleanup") }
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Button("Dubletten suchen …") { if let model { openWindow(id: "duplicates", value: model.id) } }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(model == nil)
        }

        CommandMenu("Objekt") {
            Button("Übersicht") { model?.previewURL = model?.selection?.url }
                .keyboardShortcut("y")
                .disabled(model?.selection == nil)
            Button("Im Finder zeigen") { if let model, let node = model.selection { model.reveal(node) } }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(model?.selection == nil)
            Button("Pfad kopieren") { if let model, let node = model.selection { model.copyPath(node) } }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(model?.selection == nil)
            Divider()
            Button("Vergrößern") { model?.zoomIn() }
                .keyboardShortcut(.downArrow)
                .disabled(model?.canZoomIn != true)
            Button("Eine Ebene höher") { model?.zoomOut() }
                .keyboardShortcut(.upArrow)
                .disabled(model?.canZoomOut != true)
            Divider()
            Button("In den Papierkorb legen …") { model?.requestTrash(model?.selection) }
                .keyboardShortcut(.delete)
                .disabled(model?.canTrash != true)
            Divider()
            let photo = (model?.selection).flatMap(PhotoLibrary.photo(for:))
            #if !APPSTORE
            Button("In Fotos zeigen") { if let photo { model?.showInPhotos(photo) } }
                .disabled(photo == nil)
            #endif
            Button("In Fotos löschen …") { model?.photoToDelete = photo }
                .disabled(photo == nil)
        }

        CommandGroup(replacing: .help) {
            Button("SpaceGlance Hilfe") { openWindow(id: "help") }
                .keyboardShortcut("?")
            #if !APPSTORE
            Divider()
            Button("SpaceGlance unterstützen …") { Support.open() }
            #endif
        }
    }
}
