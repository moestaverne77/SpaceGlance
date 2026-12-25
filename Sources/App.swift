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

        Window("Aufräumen", id: "cleanup") { CleanupView(model: model) }
            .defaultSize(width: 760, height: 600)
            .windowResizability(.contentMinSize)

        Window("Dubletten", id: "duplicates") { DuplicatesView(model: model) }
            .defaultSize(width: 820, height: 620)
            .windowResizability(.contentMinSize)

        Window("Software-Update", id: "update") { UpdateView() }
            .windowResizability(.contentSize)
    }
}

struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        SidebarCommands()

        CommandGroup(after: .appInfo) {
            Button("Nach Updates suchen …") {
                openWindow(id: "main")
                Task {
                    await UpdateChecker.shared.check(manual: true)
                    if UpdateChecker.shared.available != nil { openWindow(id: "update") }
                }
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("Ordner öffnen …") { openWindow(id: "main"); model.showFolderPicker = true }
                .keyboardShortcut("o")
            Button("Neu einlesen") { model.rescan() }
                .keyboardShortcut("r")
                .disabled(model.root == nil)
        }

        CommandGroup(after: .newItem) {
            Button("Aufräumen …") { openWindow(id: "cleanup") }
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Button("Dubletten suchen …") { openWindow(id: "duplicates") }
                .keyboardShortcut("d", modifiers: [.command, .shift])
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
            Divider()
            let photo = model.selection.flatMap(PhotoLibrary.photo(for:))
            Button("In Fotos zeigen") { if let photo { model.showInPhotos(photo) } }
                .disabled(photo == nil)
            Button("In Fotos löschen …") { openWindow(id: "main"); model.photoToDelete = photo }
                .disabled(photo == nil)
        }

        CommandGroup(replacing: .help) {
            Button("SpaceGlance Hilfe") { openWindow(id: "help") }
                .keyboardShortcut("?")
        }
    }
}
