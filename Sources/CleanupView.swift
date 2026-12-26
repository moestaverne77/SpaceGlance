import SwiftUI

struct CleanupView: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Cleanup.Item]?
    @State private var trashSize: Int64 = 0
    @State private var chosen: Set<URL> = []
    @State private var confirmEmpty = false
    /// nil, wenn macOS die Liste nicht herausgibt.
    @State private var snapshots: [Snapshots.Item]?
    @State private var purgeable: Int64?
    /// Inhalt von "Zuletzt gelöscht" je Mediathek, nil, wenn sich keine lesen lässt.
    @State private var photosTrash: [PhotosTrash.Item]?
    @State private var confirmSnapshots = false
    @State private var deletingSnapshots = false

    private var total: Int64 {
        (items ?? []).filter { chosen.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hake an, was in den Papierkorb soll. Der Platz wird erst frei, wenn der Papierkorb geleert ist.")
                .foregroundStyle(.secondary)

            if !Access.shared.covers(FileManager.default.userHome) {
                ContentUnavailableView {
                    Label("Benutzerordner freigeben", systemImage: "folder.badge.person.crop")
                } description: {
                    Text("Caches, Protokolle und Installationsdateien liegen in deinem Benutzerordner. SpaceGlance darf ihn erst lesen, wenn du ihn freigibst.")
                } actions: {
                    Button("Benutzerordner freigeben …") {
                        if Access.shared.request(FileManager.default.userHome) != nil {
                            items = nil
                            Task { await reload() }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let items {
                List {
                    if !Distribution.isAppStore { snapshotSection }
                    ForEach(Cleanup.Category.allCases, id: \.self) { category in
                        section(category, items.filter { $0.category == category })
                    }
                    if items.isEmpty {
                        Text("Nichts Größeres gefunden.").foregroundStyle(.secondary)
                    }
                }
                .listStyle(.bordered)
            } else {
                ProgressView("Suche nach Platzfressern …")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if !Distribution.isAppStore {
                HStack {
                    Text("Papierkorb: \(trashSize.byteText)").monospacedDigit()
                    Button("Papierkorb leeren …") { confirmEmpty = true }
                        .disabled(trashSize == 0)
                    Spacer()
                }
            }
            ForEach(photosTrash ?? []) { item in
                HStack {
                    Text("Zuletzt gelöscht in „\(item.name)“: \(item.size.byteText), Anzahl: \(item.count.formatted())")
                        .monospacedDigit()
                        .help("Gezählt sind die Originale auf diesem Mac. Bilder, die nur in iCloud liegen, belegen hier keinen Platz.")
                    Button("Fotos öffnen") { NSWorkspace.shared.open(item.library) }
                        .help("Wähle in Fotos „Zuletzt gelöscht“ und dann „Alle löschen“.")
                    Spacer()
                }
            }
            // Nur wenn sich die Mediathek nicht lesen lässt: die selbst gezählten Löschungen.
            if photosTrash == nil && model.recentlyDeletedPhotos > 0 {
                HStack {
                    Label(model.recentlyDeletedPhotos == 1
                            ? String(localized: "1 Foto liegt noch in „Zuletzt gelöscht“.")
                            : String(localized: "\(model.recentlyDeletedPhotos.formatted()) Fotos liegen noch in „Zuletzt gelöscht“."),
                          systemImage: "photo.on.rectangle")
                        .help("Gezählt werden nur Fotos, die du in den letzten 30 Tagen über SpaceGlance gelöscht hast.")
                    Button("Fotos öffnen") { PhotoLibrary.openApp() }
                        .help("Wähle in Fotos „Zuletzt gelöscht“ und dann „Alle löschen“.")
                    Button("Ausblenden") { model.dismissDeletedPhotos() }
                        .buttonStyle(.link)
                    Spacer()
                }
            }
            HStack {
                Text("Ausgewählt: \(total.byteText)").monospacedDigit()
                Spacer()
                Button("Schließen", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("In den Papierkorb legen") {
                    let urls = (items ?? []).map(\.url).filter(chosen.contains)
                    model.remove(app: nil, leftovers: urls)
                    Task { await reload() }
                }
                .disabled(chosen.isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 640, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
        .task { await reload() }
        // Nach dem Leeren in Fotos stimmt die Anzeige wieder, sobald man zurückkommt.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await reloadPhotos() }
        }
        #if !APPSTORE
        .confirmationDialog("Papierkorb endgültig leeren?", isPresented: $confirmEmpty) {
            Button("Endgültig löschen", role: .destructive) {
                model.emptyTrash()
                Task { await reload() }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alles im Papierkorb wird gelöscht, auch von angeschlossenen Laufwerken. Das lässt sich nicht widerrufen.")
        }
        .confirmationDialog("Lokale Schnappschüsse löschen?", isPresented: $confirmSnapshots) {
            Button("Endgültig löschen", role: .destructive) {
                let items = snapshots ?? []
                deletingSnapshots = true
                Task {
                    await model.deleteSnapshots(items)
                    deletingSnapshots = false
                    await reload()
                }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Dateistände, die nur in diesen Schnappschüssen liegen, lassen sich danach nicht wiederherstellen. Backups auf einer Time-Machine-Festplatte bleiben erhalten.")
        }
        #endif
        .errorAlert(model)
    }

    private var snapshotSection: some View {
        Section {
            if let snapshots {
                if snapshots.isEmpty { Text("Keine vorhanden.").foregroundStyle(.secondary) }
                if !snapshots.isEmpty, let purgeable {
                    HStack {
                        Text("Löschbarer Speicher insgesamt")
                        Spacer()
                        Text("bis zu \(purgeable.byteText)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .help("macOS nennt keine Größe einzelner Schnappschüsse. Diese Summe kann auch andere löschbare Daten enthalten.")
                }
                ForEach(snapshots) { snapshot in
                    Label(snapshot.date.formatted(date: .abbreviated, time: .shortened),
                          systemImage: "clock.arrow.circlepath")
                }
            } else {
                Text("macOS hat die Liste nicht herausgegeben.").foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                VStack(alignment: .leading) {
                    Text("Lokale Schnappschüsse")
                    Text("Time Machine hält darin frühere Dateistände fest. macOS löscht sie bei Platzbedarf selbst.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if deletingSnapshots {
                    ProgressView().controlSize(.small)
                } else if snapshots?.isEmpty == false {
                    Button("Alle löschen …") { confirmSnapshots = true }
                        .buttonStyle(.link)
                }
            }
        }
    }

    @ViewBuilder private func section(_ category: Cleanup.Category, _ entries: [Cleanup.Item]) -> some View {
        if !entries.isEmpty {
            let urls = Set(entries.map(\.url))
            Section {
                ForEach(entries) { item in
                    Toggle(isOn: Binding(get: { chosen.contains(item.url) },
                                         set: { if $0 { chosen.insert(item.url) } else { chosen.remove(item.url) } })) {
                        HStack {
                            FileLabel(url: item.url)
                            Spacer()
                            Text(item.size.byteText).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(category.title) · \(entries.reduce(0) { $0 + $1.size }.byteText)")
                        Text(category.hint).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(urls.isSubset(of: chosen) ? String(localized: "Keine") : String(localized: "Alle")) {
                        if urls.isSubset(of: chosen) { chosen.subtract(urls) } else { chosen.formUnion(urls) }
                    }
                    .buttonStyle(.link)
                }
            }
        }
    }

    private func reloadPhotos() async {
        model.refreshDeletedPhotos()
        // Das liest die interne Datenbank von Fotos, im App Store bleibt es beim einfachen Hinweis.
        if !Distribution.isAppStore { photosTrash = await Task.detached { PhotosTrash.find() }.value }
    }

    private func reload() async {
        await reloadPhotos()
        let found = await Task.detached { Cleanup.find() }.value
        if !Distribution.isAppStore {
            let system = await Task.detached { (Cleanup.trashSize(), Snapshots.list(), Snapshots.purgeable()) }.value
            trashSize = system.0
            snapshots = system.1
            purgeable = system.2
        }
        items = found
        await OpenWindows.shared.refreshVolumes()
        chosen.formIntersection(found.map(\.url))
    }
}
