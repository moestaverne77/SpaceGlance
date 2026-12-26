import SwiftUI

/// Zeigt vor dem Löschen einer App, was zu ihr gehört.
struct RemoveAppView: View {
    let model: AppModel
    let node: FileNode
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Leftovers.Item]?
    @State private var chosen: Set<URL> = []
    @State private var removeApp = true

    private var isRunning: Bool {
        guard let id = Bundle(url: node.url)?.bundleIdentifier else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    private var total: Int64 {
        (items ?? []).filter { chosen.contains($0.url) }.reduce(removeApp ? node.size : 0) { $0 + $1.size }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("„\(node.displayName)“ entfernen").font(.headline)
            Text("Hake an, was in den Papierkorb soll. Treffer, die nur denselben Namen tragen, bitte vorher prüfen.")
                .foregroundStyle(.secondary)

            List {
                row(isOn: $removeApp, url: node.url, size: node.size, note: String(localized: "App"))
                ForEach(items ?? []) { item in
                    row(isOn: Binding(get: { chosen.contains(item.url) },
                                      set: { if $0 { chosen.insert(item.url) } else { chosen.remove(item.url) } }),
                        url: item.url, size: item.size,
                        note: note(for: item.match))
                }
                if items == nil {
                    ProgressView("Suche zugehörige Dateien …").controlSize(.small)
                } else if items?.isEmpty == true {
                    Text("Keine weiteren Dateien gefunden.").foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered)

            if isRunning {
                Label("Die App läuft noch. Beende sie zuerst.", systemImage: "exclamationmark.triangle")
            }

            if !Access.shared.covers(FileManager.default.userHome) {
                HStack {
                    Text("Zugehörige Dateien findet SpaceGlance erst, wenn du deinen Benutzerordner freigibst.")
                        .foregroundStyle(.secondary)
                    Button("Benutzerordner freigeben …") {
                        if Access.shared.request(FileManager.default.userHome) != nil { Task { await load() } }
                    }
                }
            }

            HStack {
                Text("Ausgewählt: \(total.byteText)").monospacedDigit()
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("In den Papierkorb legen", role: .destructive) {
                    let urls = (items ?? []).map(\.url).filter(chosen.contains)
                    dismiss()
                    model.remove(app: removeApp ? node : nil, leftovers: urls)
                }
                .disabled(items == nil || (!removeApp && chosen.isEmpty))
            }
        }
        .padding(20)
        .frame(minWidth: 620, idealWidth: 720, maxWidth: .infinity, minHeight: 460, idealHeight: 540, maxHeight: .infinity)
        .task { await load() }
    }

    private func load() async {
        let app = node.url
        let found = await Task.detached { Leftovers.find(for: app) }.value
        chosen = Set(found.filter { $0.match == .identifier || $0.match == .crashReport }.map(\.url))
        items = found
    }

    private func note(for match: Leftovers.Match) -> String {
        switch match {
        case .identifier: String(localized: "Gehört zur App")
        case .crashReport: String(localized: "Absturzbericht")
        case .name: String(localized: "Nur gleicher Name – bitte prüfen")
        case .vendor: String(localized: "Vom selben Hersteller – wird vielleicht noch von anderen Programmen gebraucht")
        }
    }

    private func row(isOn: Binding<Bool>, url: URL, size: Int64, note: String) -> some View {
        Toggle(isOn: isOn) {
            HStack {
                FileLabel(url: url, note: note)
                Spacer()
                Text(size.byteText).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}
