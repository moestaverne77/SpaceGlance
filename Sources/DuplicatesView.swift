import QuickLook
import SwiftUI

@MainActor @Observable
final class DuplicateSearch {
    private(set) var groups: [Duplicates.Group]?
    /// nil, wenn gerade nicht gesucht wird.
    private(set) var progress: Double?
    var chosen: Set<URL> = []
    @ObservationIgnored private var task: Task<Void, Never>?

    var total: Int64 {
        (groups ?? []).reduce(0) { sum, group in
            sum + group.size * Int64(group.files.filter { chosen.contains($0.url) }.count)
        }
    }

    func start(in root: FileNode) {
        reset()
        progress = 0
        let urls = Duplicates.candidates(in: root)
        task = Task {
            let (updates, continuation) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
            let worker = Task.detached(priority: .userInitiated) {
                defer { continuation.finish() }
                return try Duplicates.find(urls) { continuation.yield($0) }
            }
            await withTaskCancellationHandler {
                for await value in updates where !Task.isCancelled { progress = value }
                let result = try? await worker.value
                if !Task.isCancelled { groups = result; progress = nil }
            } onCancel: {
                worker.cancel()
            }
        }
    }

    func reset() {
        task?.cancel()
        groups = nil
        progress = nil
        chosen = []
    }

    /// Eine Datei jeder Gruppe muss immer übrig bleiben.
    func mayChoose(_ file: Duplicates.File, in group: Duplicates.Group) -> Bool {
        chosen.contains(file.url) || group.files.filter { !chosen.contains($0.url) }.count > 1
    }

    /// Alles außer der ältesten Datei jeder Gruppe.
    func chooseCopies() { chosen = Set((groups ?? []).flatMap { $0.files.dropFirst().map(\.url) }) }

    func trash(with model: AppModel) async {
        let groups = self.groups ?? [], chosen = self.chosen
        let urls = await Task.detached { Duplicates.removable(chosen, in: groups) }.value
        if urls.count < chosen.count {
            model.errorMessage = String(localized: "Einige Dateien haben sich seit der Suche geändert und wurden nicht gelöscht. Suche bitte erneut.")
        }
        model.remove(app: nil, leftovers: urls)
        self.groups = groups.compactMap { group in
            var group = group
            group.files.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
            return group.files.count > 1 ? group : nil
        }
        self.chosen = []
    }
}

struct DuplicatesView: View {
    let model: AppModel
    @State private var search = DuplicateSearch()
    @State private var previewURL: URL?
    @State private var confirm = false
    @Environment(\.openWindow) private var openWindow

    /// Mehr Gruppen machen die Liste träge. Die größten stehen vorn.
    private static let limit = 500

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dateien mit genau gleichem Inhalt ab 1 MB. Programme, Systemordner, versteckte Ordner und Pakete wie die Fotomediathek werden nicht durchsucht.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if search.groups?.isEmpty == false { actions }
        }
        .padding(20)
        .frame(minWidth: 640, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
        .quickLookPreview($previewURL)
        .errorAlert(model)
        // Nach einem neuen Einlesen passt das alte Ergebnis nicht mehr.
        .onChange(of: model.root?.id) { search.reset() }
        .onDisappear { search.reset() }
        .confirmationDialog("Ausgewählte Dubletten in den Papierkorb legen?", isPresented: $confirm) {
            Button("In den Papierkorb legen", role: .destructive) { Task { await search.trash(with: model) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Von jeder Gruppe bleibt mindestens eine Datei erhalten.")
        }
    }

    @ViewBuilder private var content: some View {
        if let progress = search.progress {
            VStack(spacing: 12) {
                ProgressView(value: progress) { Text("Dateien werden verglichen …") }
                Button("Abbrechen", role: .cancel) { search.reset() }
                    .keyboardShortcut(.cancelAction)
            }
            .frame(maxWidth: 400)
        } else if let groups = search.groups {
            if groups.isEmpty {
                ContentUnavailableView("Keine Dubletten gefunden", systemImage: "checkmark.circle")
            } else {
                list(groups)
            }
        } else if let root = model.root {
            ContentUnavailableView {
                Label("Dubletten suchen", systemImage: "doc.on.doc")
            } description: {
                Text("Durchsucht wird „\(root.displayName)“. Das kann einige Minuten dauern.")
            } actions: {
                Button("Suche starten") { search.start(in: root) }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView {
                Label("Noch nichts eingelesen", systemImage: "doc.on.doc")
            } description: {
                Text("Lies zuerst im Hauptfenster ein Laufwerk oder einen Ordner ein.")
            } actions: {
                Button("Hauptfenster öffnen") { openWindow(id: "main") }
            }
        }
    }

    private func list(_ groups: [Duplicates.Group]) -> some View {
        List {
            ForEach(groups.prefix(Self.limit)) { group in
                Section {
                    ForEach(group.files) { file in row(file, in: group) }
                } header: {
                    HStack {
                        Text("\(group.files.count.formatted()) × \(group.size.byteText)").monospacedDigit()
                        Spacer()
                        Text("Einsparung: \(group.waste.byteText)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            if groups.count > Self.limit {
                Text("\((groups.count - Self.limit).formatted()) kleinere Gruppen ausgeblendet").foregroundStyle(.secondary)
            }
        }
        .listStyle(.bordered)
    }

    private func row(_ file: Duplicates.File, in group: Duplicates.Group) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { search.chosen.contains(file.url) },
                                 set: { if $0 { search.chosen.insert(file.url) } else { search.chosen.remove(file.url) } })) {
                VStack(alignment: .leading) {
                    Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Text((file.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                .help(file.url.path)
            }
            .disabled(!search.mayChoose(file, in: group))
            Spacer()
            Text(file.created.formatted(date: .abbreviated, time: .shortened))
                .monospacedDigit().foregroundStyle(.secondary)
                .help("Erstellt")
            Button("Übersicht", systemImage: "eye") { previewURL = file.url }
                .help("Übersicht (Quick Look)")
            Button("Im Finder zeigen", systemImage: "magnifyingglass") {
                NSWorkspace.shared.activateFileViewerSelecting([file.url])
            }
            .help("Im Finder zeigen")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var actions: some View {
        HStack {
            Button("Alle außer der ältesten auswählen") { search.chooseCopies() }
            Button("Auswahl aufheben") { search.chosen = [] }
                .disabled(search.chosen.isEmpty)
            Spacer()
            Text("Ausgewählt: \(search.total.byteText)").monospacedDigit()
            Button("In den Papierkorb legen …") { confirm = true }
                .disabled(search.chosen.isEmpty)
        }
    }
}
