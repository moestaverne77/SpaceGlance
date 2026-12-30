import SwiftUI
import QuickLook
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var showKinds = true
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 240, ideal: 320)
        } detail: {
            detail
                .toolbar { toolbar }
        }
        // Der Inspektor muss außen um die NavigationSplitView liegen: Nur dann bekommt er einen eigenen
        // Abschnitt in der Symbolleiste, und die Aktionen enden links von seiner Trennlinie.
        .inspector(isPresented: kindsShown) {
            KindsView(model: model)
                .inspectorColumnWidth(min: 240, ideal: 300)
                .toolbar {
                    Spacer()
                    Button("Dateiarten", systemImage: "sidebar.trailing") { showKinds.toggle() }
                        .disabled(!hasContent)
                        .help("Dateiarten ein- oder ausblenden")
                }
        }
        .navigationTitle(model.zoomRoot?.displayName ?? "SpaceGlance")
        .navigationSubtitle(subtitle)
        .fileImporter(isPresented: $model.showFolderPicker, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.scan(url) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, url.hasDirectoryPath else { return false }
            model.scan(url)
            return true
        }
        .quickLookPreview($model.previewURL)
        .updateNotice()
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshVolume() }
        }
        #if !APPSTORE
        .onAppear { UpdateChecker.shared.watch() }
        #endif
        .sheet(item: $model.appToRemove) { RemoveAppView(model: model, node: $0) }
        .confirmationDialog(String(localized: "„\(model.trashCandidate?.displayName ?? "")“ in den Papierkorb legen?"),
                            isPresented: Binding(get: { model.trashCandidate != nil },
                                                 set: { if !$0 { model.trashCandidate = nil } }),
                            presenting: model.trashCandidate) { node in
            Button("In den Papierkorb legen", role: .destructive) { model.moveToTrash(node) }
            Button("Abbrechen", role: .cancel) {}
        } message: { node in
            Text("\(node.size.byteText)\n\(node.url.path)")
        }
        .confirmationDialog("Foto in Fotos löschen?",
                            isPresented: Binding(get: { model.photoToDelete != nil },
                                                 set: { if !$0 { model.photoToDelete = nil } }),
                            presenting: model.photoToDelete) { photo in
            Button("In Fotos löschen", role: .destructive) { model.deleteInPhotos(photo) }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Mit iCloud-Fotos verschwindet es auf allen deinen Geräten. In Fotos liegt es noch bis zu 30 Tage unter „Zuletzt gelöscht“.")
        }
        .alert("Foto gelöscht", isPresented: $model.photoDeleted) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Der Platz wird erst frei, wenn du in Fotos das Album „Zuletzt gelöscht“ leerst.")
        }
        .errorAlert(model)
    }

    private var hasContent: Bool { model.root != nil || model.progress != nil }

    /// Auf der Startseite gibt es noch keine Dateiarten. Die leere Spalte würde nur Platz wegnehmen.
    private var kindsShown: Binding<Bool> {
        Binding(get: { showKinds && hasContent }, set: { if hasContent { showKinds = $0 } })
    }

    private var subtitle: String {
        guard let node = model.zoomRoot else { return "" }
        var text = String(localized: "\(node.size.byteText) · \(node.fileCount.formatted()) Dateien")
        if node === model.root, let used = model.volumeUsed {
            text += " · " + String(localized: "laut macOS belegt: \(used.byteText)")
        }
        return text
    }

    @ViewBuilder private var detail: some View {
        if let progress = model.progress {
            VStack(spacing: 12) {
                if let used = model.volumeUsed, used > 0 {
                    // Nur eine Schätzung: Schnappschüsse und gesperrte Ordner zählen zum belegten Platz,
                    // lassen sich aber nicht einlesen. Deshalb vor dem Ende nie 100 % anzeigen.
                    let fraction = min(Double(progress.bytes) / Double(used), 0.99)
                    ProgressView(value: fraction) {
                        Text("Wird eingelesen …")
                    } currentValueLabel: {
                        Text("etwa \(fraction.formatted(.percent.precision(.fractionLength(0))))").monospacedDigit()
                    }
                } else {
                    ProgressView()
                }
                Text("\(progress.files.formatted()) Dateien · \(progress.bytes.byteText)").monospacedDigit()
                if let used = model.volumeUsed {
                    Text("Laut macOS belegt: \(used.byteText)").foregroundStyle(.secondary)
                }
                Text(progress.path)
                    .font(.callout).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Button("Abbrechen", role: .cancel) { model.cancelScan() }
                    .keyboardShortcut(.cancelAction)
            }
            .frame(maxWidth: 480)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.root != nil {
            VStack(spacing: 0) {
                // Mit Vollzugriff bliebe der Rat wirkungslos: Einige Ordner sperrt macOS für jede App.
                if !model.locked.isEmpty && !model.fullDiskAccess { AccessBanner(count: model.locked.count) }
                switch model.viewMode {
                case .tiles: TreemapView(model: model)
                case .columns: ColumnsView(model: model)
                }
            }
        } else {
            StartView(model: model)
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button("Eine Ebene höher", systemImage: "chevron.up") { model.zoomOut() }
                .disabled(!model.canZoomOut)
                .help("Eine Ebene höher")
        }
        ToolbarItem {
            Picker("Ansicht", selection: $model.viewMode) {
                Label("Kacheln", systemImage: "square.grid.3x3.square").tag(ViewMode.tiles)
                Label("Spalten", systemImage: "rectangle.split.3x1").tag(ViewMode.columns)
            }
            .pickerStyle(.segmented)
            .help("Als Kacheln oder Spalten anzeigen")
        }
        ToolbarItemGroup {
            Button("Ordner öffnen", systemImage: "folder") { model.showFolderPicker = true }
                .help("Ordner oder Laufwerk einlesen")
            Menu("Neu einlesen", systemImage: "arrow.clockwise") {
                Button("Ordner neu einlesen") { model.refresh(model.selection) }
                    .disabled(!model.canRefresh)
                Button("Alles neu einlesen") { model.rescan() }
            }
            .disabled(model.root == nil)
            .help("Den ausgewählten Ordner oder alles neu einlesen")
            Button("Aufräumen", systemImage: "sparkles") { openWindow(id: "cleanup") }
                .help("Aufräumen: typische Platzfresser finden")
            Button("Dubletten", systemImage: "doc.on.doc") { openWindow(id: "duplicates", value: model.id) }
                .help("Dubletten: Dateien mit gleichem Inhalt finden")
            Button("Übersicht", systemImage: "eye") { model.previewURL = model.selection?.url }
                .disabled(model.selection == nil)
                .help("Übersicht (Quick Look)")
            Button("Im Finder zeigen", systemImage: "magnifyingglass") {
                if let node = model.selection { model.reveal(node) }
            }
            .disabled(model.selection == nil)
            .help("Im Finder zeigen")
            Button("In den Papierkorb legen", systemImage: "trash") { model.requestTrash(model.selection) }
                .disabled(!model.canTrash)
                .help("In den Papierkorb legen")
        }
    }
}

/// Startseite mit den angeschlossenen Laufwerken.
struct StartView: View {
    let model: AppModel
    @State private var volumes: [URL] = []

    var body: some View {
        // Bei vielen Laufwerken oder niedrigem Fenster wird gescrollt, sonst steht alles mittig.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: reload)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in reload() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in reload() }
    }

    private var content: some View {
        VStack(spacing: 20) {
            Image(systemName: "square.grid.3x3.square")
                .font(.system(size: 44)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Was belegt den Speicher?").font(.title2.bold())
                Text("Wähle ein Laufwerk oder einen Ordner. Du kannst auch einen Ordner in das Fenster ziehen.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            VStack(spacing: 8) {
                // Untereinander, damit auch viele Laufwerke in ein schmales Fenster passen.
                ForEach(volumes, id: \.self) { url in
                    Button {
                        if let allowed = Access.shared.request(url) { model.scan(allowed) }
                    } label: {
                        Label(FileManager.default.displayName(atPath: url.path), systemImage: "internaldrive")
                            .lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Button { model.showFolderPicker = true } label: {
                    Text("Ordner wählen …").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
            .controlSize(.large)
            .frame(maxWidth: 300)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private func reload() {
        volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                        options: [.skipHiddenVolumes]) ?? []
    }
}

/// Hinweis, wenn macOS den Zugriff auf einzelne Ordner verweigert hat.
struct AccessBanner: View {
    let count: Int

    var body: some View {
        HStack {
            Label("\(count.formatted()) Objekte konnten nicht gelesen werden. Für ein vollständiges Ergebnis braucht SpaceGlance den Festplattenvollzugriff.",
                  systemImage: "lock")
            Spacer()
            AccessButton().fixedSize()
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AccessButton: View {
    var body: some View {
        Button("Systemeinstellungen öffnen") {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

/// Eine Zeile der Ordnerliste. Die Liste ist bewusst flach: Mit verschachtelten DisclosureGroups stürzt SwiftUI ab,
/// wenn ein Ordner zuklappt, in dem weitere Ordner offen sind.
struct SidebarRow: Identifiable {
    enum ID: Hashable { case node(ObjectIdentifier), rest(ObjectIdentifier) }

    let node: FileNode
    let depth: Int
    /// So viele kleinere Einträge von `node` fehlen in der Liste. nil bei einer gewöhnlichen Zeile.
    var hidden: Int?

    var id: ID { hidden == nil ? .node(node.id) : .rest(node.id) }

    /// Mehr Zeilen pro Ordner würden die Liste träge machen.
    private static let limit = 500

    /// Alle sichtbaren Zeilen von oben nach unten.
    static func visible(from root: FileNode, isOpen: (FileNode) -> Bool) -> [SidebarRow] {
        var rows: [SidebarRow] = []
        var stack = [SidebarRow(node: root, depth: 0)]
        while let row = stack.popLast() {
            rows.append(row)
            guard row.hidden == nil, isOpen(row.node) else { continue }
            let children = row.node.children
            if children.count > limit {
                stack.append(SidebarRow(node: row.node, depth: row.depth + 1, hidden: children.count - limit))
            }
            stack.append(contentsOf: children.prefix(limit).reversed().map { SidebarRow(node: $0, depth: row.depth + 1) })
        }
        return rows
    }
}

struct SidebarView: View {
    let model: AppModel

    private var rows: [SidebarRow] {
        // Der Baum selbst wird nicht beobachtet, seine Änderungen zeigt nur die Revision an.
        _ = model.revision
        guard let root = model.root else { return [] }
        return SidebarRow.visible(from: root) { model.listsContents($0) && model.expanded.contains($0.id) }
    }

    var body: some View {
        let rows = rows
        ScrollViewReader { proxy in
            List(selection: Binding(get: { model.selection.map { SidebarRow.ID.node($0.id) } },
                                    set: { id in model.select(rows.first { $0.id == id }?.node) })) {
                ForEach(rows) { row in
                    if let hidden = row.hidden {
                        Text("\(hidden.formatted()) kleinere Objekte ausgeblendet")
                            .foregroundStyle(.secondary)
                            .padding(.leading, NodeRow.indent(row.depth))
                            .selectionDisabled()
                    } else {
                        NodeRow(model: model, node: row.node, depth: row.depth, size: row.node.size,
                                opens: model.listsContents(row.node), isOpen: model.expanded.contains(row.node.id))
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    #if !APPSTORE
                    UpdateButton()
                    SupportButton().padding(.top, 12)
                    #endif
                    if let volume = model.volume { StorageBar(model: model, volume: volume) } else { Spacer().frame(height: 12) }
                }
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            // Am List-Objekt befestigt, reagiert das Menü auf der ganzen Zeile.
            .contextMenu(forSelectionType: SidebarRow.ID.self) { ids in
                if let row = rows.first(where: { ids.contains($0.id) }), row.hidden == nil {
                    NodeMenu(model: model, node: row.node)
                }
            }
            .onChange(of: model.selection?.id) { _, id in
                if let id { proxy.scrollTo(SidebarRow.ID.node(id)) }
                // Eine offene Vorschau folgt der Auswahl, wie im Finder.
                if model.previewURL != nil { model.previewURL = model.selection?.url }
            }
            // Leertaste öffnet und schließt die Vorschau, wie im Finder.
            .onKeyPress(.space) {
                model.togglePreview() ? .handled : .ignored
            }
            .onKeyPress(.rightArrow) { openSelection() }
            .onKeyPress(.leftArrow) { closeSelection() }
            .overlay {
                if model.root == nil {
                    Text("Noch nichts eingelesen").foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Pfeil nach rechts klappt auf, danach geht er zum ersten Eintrag.
    private func openSelection() -> KeyPress.Result {
        guard let node = model.selection, model.listsContents(node) else { return .ignored }
        if !model.expanded.contains(node.id) {
            model.setExpanded(node, true)
        } else if let first = node.children.first {
            model.select(first)
        }
        return .handled
    }

    /// Pfeil nach links klappt zu, danach geht er zum übergeordneten Ordner.
    private func closeSelection() -> KeyPress.Result {
        guard let node = model.selection else { return .ignored }
        if model.listsContents(node) && model.expanded.contains(node.id) {
            model.setExpanded(node, false)
        } else if node !== model.root, let parent = node.parent {
            model.select(parent)
        }
        return .handled
    }
}

struct NodeRow: View {
    let model: AppModel
    let node: FileNode
    let depth: Int
    let size: Int64
    let opens: Bool
    let isOpen: Bool

    static func indent(_ depth: Int) -> CGFloat { CGFloat(depth) * 12 }

    var body: some View {
        HStack(spacing: 4) {
            Button { model.setExpanded(node, !isOpen) } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 14, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(opens ? 1 : 0)
            .disabled(!opens)
            .accessibilityHidden(!opens)
            .accessibilityLabel(isOpen ? String(localized: "Zuklappen") : String(localized: "Aufklappen"))
            Label(node.displayName, systemImage: node.symbol).lineLimit(1)
            Spacer()
            Text(size.byteText).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.leading, Self.indent(depth))
    }
}

extension FileNode {
    var symbol: String {
        if isPackage {
            switch url.pathExtension.lowercased() {
            case "photoslibrary": return "photo.on.rectangle"
            case "app": return "app"
            default: return "shippingbox"
            }
        }
        return isDirectory ? "folder" : "doc"
    }
}

/// Gemeinsames Kontextmenü für Liste, Kacheln und Spalten.
struct NodeMenu: View {
    let model: AppModel
    let node: FileNode

    var body: some View {
        if model.showsContents(node) {
            Button("Vergrößern") { model.zoom(to: node) }
        }
        if node.isPackage && node !== model.root {
            Button(model.showsContents(node) ? String(localized: "Paketinhalt ausblenden")
                                              : String(localized: "Paketinhalt anzeigen")) {
                model.togglePackage(node)
            }
            if node.url.pathExtension.lowercased() == "photoslibrary" {
                Button("In Fotos öffnen") { model.open(node) }
            }
        }
        if node.url.pathExtension.lowercased() != "photoslibrary" {
            Button(node.isDirectory && !node.isPackage ? String(localized: "Im Finder öffnen")
                                                       : String(localized: "Öffnen")) { model.open(node) }
        }
        if let photo = PhotoLibrary.photo(for: node) {
            #if !APPSTORE
            Button("In Fotos zeigen") { model.showInPhotos(photo) }
            #endif
            Button("In Fotos löschen …", role: .destructive) { model.photoToDelete = photo }
        }
        Button("Übersicht") { model.previewURL = node.url }
        Button("Im Finder zeigen") { model.reveal(node) }
        Button("Pfad kopieren") { model.copyPath(node) }
        Button("Ordner neu einlesen") { model.refresh(node) }
            .disabled(!model.canRefresh)
        Divider()
        Button("In den Papierkorb legen …", role: .destructive) { model.requestTrash(node) }
            .disabled(!model.mayTrash(node))
    }
}

struct KindsView: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: $model.highlightedKind) {
            Section("Dateiarten") {
                ForEach(model.kinds) { kind in
                    HStack {
                        RoundedRectangle(cornerRadius: 3).fill(kind.color).frame(width: 12, height: 12)
                        VStack(alignment: .leading) {
                            Text(kind.label).lineLimit(1)
                            Text("\(kind.count.formatted()) Dateien").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(kind.size.byteText).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    // Ein zweiter Klick hebt die Auswahl auf, das kann die Liste nicht von selbst.
                    .simultaneousGesture(TapGesture().onEnded { model.clickKind(kind.id) })
                    .help(kind.label)
                    .tag(kind.id)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .onExitCommand { model.highlightedKind = nil }
    }
}
