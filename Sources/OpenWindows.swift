import SwiftUI

/// Die offenen Hauptfenster. Jedes hat sein eigenes Modell mit eigenem Ordner oder Volume.
@MainActor @Observable
final class OpenWindows {
    static let shared = OpenWindows()
    private(set) var models: [AppModel] = []

    func add(_ model: AppModel) { if !models.contains(where: { $0 === model }) { models.append(model) } }

    func remove(_ model: AppModel) {
        models.removeAll { $0 === model }
        // Sonst liefe das Einlesen weiter, und der Baum bliebe im Speicher.
        model.close()
    }

    func model(_ id: UUID?) -> AppModel? { models.first { $0.id == id } }

    /// Gelöschtes verschwindet in allen Fenstern, die es zeigen.
    func forget(_ urls: [URL]) {
        for model in models { model.forget(urls) }
    }

    func refreshVolumes() async {
        for model in models { await model.refreshVolume() }
    }
}

struct MainWindow: View {
    @State private var model = AppModel()

    var body: some View {
        ContentView(model: model)
            .frame(minWidth: 1000, minHeight: 500)
            // Die Menüs wirken auf das Fenster, das gerade vorn ist.
            .focusedSceneValue(model)
            .onAppear { OpenWindows.shared.add(model) }
            .onDisappear { OpenWindows.shared.remove(model) }
    }
}

/// Dubletten im Ordner des Hauptfensters, aus dem die Suche geöffnet wurde.
struct DuplicatesWindow: View {
    let id: UUID?

    var body: some View {
        if let model = OpenWindows.shared.model(id) {
            DuplicatesView(model: model)
        } else {
            ContentUnavailableView("Das zugehörige Fenster ist geschlossen", systemImage: "doc.on.doc")
                .frame(minWidth: 640, minHeight: 480)
        }
    }
}

struct CleanupWindow: View {
    /// Eigenes Modell, damit Meldungen hier erscheinen. Aufgeräumt wird unabhängig von den Hauptfenstern.
    @State private var model = AppModel()

    var body: some View { CleanupView(model: model) }
}
