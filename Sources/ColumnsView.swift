import SwiftUI

/// Ordner als Spalten nebeneinander wie im Finder, in jeder Spalte das Größte oben.
struct ColumnsView: View {
    let model: AppModel
    @State private var sizes = ColumnSizes()
    @FocusState private var focused: ObjectIdentifier?
    /// Von Hand eingestellte Breiten, je Ordner.
    @State private var widths: [ObjectIdentifier: CGFloat] = [:]
    /// Breite neuer Spalten: die zuletzt eingestellte.
    @State private var usualWidth = ColumnWidth.stored

    private struct SizesKey: Equatable {
        let root: ObjectIdentifier?
        let revision: Int
        let kind: String?
    }

    /// Vom vergrößerten Ordner bis zur Auswahl. Ist ein Ordner ausgewählt, steht sein Inhalt in der letzten Spalte.
    private var folders: [FileNode] {
        guard let start = model.zoomRoot else { return [] }
        guard let selection = model.selection, selection.isInside(start) else { return [start] }
        var chain = selection === start ? [] : Array(selection.ancestors.prefix { $0 !== start }.reversed())
        if selection !== start && model.listsContents(selection) { chain.append(selection) }
        return [start] + chain
    }

    var body: some View {
        let folders = folders
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(Array(folders.enumerated()), id: \.element.id) { index, folder in
                            FolderColumn(model: model, folder: folder, sizes: sizes,
                                         selected: selected(in: index, of: folders))
                                .focused($focused, equals: folder.id)
                                .onKeyPress(.leftArrow) { moveLeft(from: index, in: folders) }
                                .onKeyPress(.rightArrow) { moveRight() }
                                .frame(width: width(of: folder))
                                .id(index)
                            ColumnDivider(width: width(of: folder),
                                          resize: { widths[folder.id] = $0 },
                                          finish: { finishResizing(folder, in: folders) },
                                          fit: {
                                              widths[folder.id] = ColumnWidth.fitting(sizes.entries(of: folder))
                                          })
                                .zIndex(1)
                        }
                    }
                }
                .onChange(of: folders.last?.id, initial: true) {
                    let last = folders.count - 1
                    // Die neue Spalte muss erst angelegt sein.
                    Task { withAnimation { proxy.scrollTo(last, anchor: .trailing) } }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            Divider()
            let shown = model.selection ?? model.zoomRoot
            StatusLine(model: model, node: model.selection, size: shown.map(sizes.size(of:)))
        }
        .task(id: SizesKey(root: model.zoomRoot?.id, revision: model.revision, kind: model.highlightedKind)) {
            if let root = model.zoomRoot { sizes = ColumnSizes(root: root, matching: model.kindFilter) }
        }
    }

    private func width(of folder: FileNode) -> CGFloat { widths[folder.id] ?? usualWidth }

    /// Neue Spalten übernehmen die Breite, die schon offenen behalten ihre.
    private func finishResizing(_ folder: FileNode, in folders: [FileNode]) {
        for other in folders where widths[other.id] == nil { widths[other.id] = usualWidth }
        usualWidth = width(of: folder)
        ColumnWidth.stored = usualWidth
    }

    private func selected(in index: Int, of folders: [FileNode]) -> FileNode? {
        if index + 1 < folders.count { return folders[index + 1] }
        return model.selection?.parent === folders[index] ? model.selection : nil
    }

    private func moveLeft(from index: Int, in folders: [FileNode]) -> KeyPress.Result {
        guard index > 0 else { return .ignored }
        model.select(folders[index])
        focused = folders[index - 1].id
        return .handled
    }

    private func moveRight() -> KeyPress.Result {
        guard let folder = model.selection, model.listsContents(folder),
              let first = sizes.entries(of: folder).first else { return .ignored }
        model.select(first)
        focused = folder.id
        return .handled
    }
}

@MainActor private enum ColumnWidth {
    static let range: ClosedRange<CGFloat> = 180...900

    static var stored: CGFloat {
        get {
            let width = UserDefaults.standard.double(forKey: "columnWidth")
            return width == 0 ? 280 : clamp(width)
        }
        set { UserDefaults.standard.set(Double(newValue), forKey: "columnWidth") }
    }

    static func clamp(_ width: CGFloat) -> CGFloat { min(max(width, range.lowerBound), range.upperBound) }

    /// So breit, dass der längste Name ganz zu sehen ist.
    static func fitting(_ entries: [FileNode]) -> CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .body)
        let longest = entries.prefix(FolderColumn.limit).map {
            ($0.displayName as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 0
        // Platz für Symbol, Größe, Balken, Pfeil, Abstände und Rollbalken
        return clamp(longest.rounded(.up) + 220)
    }
}

/// Trennlinie zum Ziehen. Ein Doppelklick passt die Spalte an den längsten Namen an.
private struct ColumnDivider: View {
    let width: CGFloat
    let resize: (CGFloat) -> Void
    let finish: () -> Void
    let fit: () -> Void
    @State private var start: CGFloat?

    var body: some View {
        Divider()
            .overlay {
                Color.clear
                    .frame(width: 9)
                    .contentShape(Rectangle())
                    .pointerStyle(.columnResize)
                    // Global gemessen, denn die Linie wandert beim Ziehen mit.
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            let from = start ?? width
                            start = from
                            resize(ColumnWidth.clamp(from + value.translation.width))
                        }
                        .onEnded { _ in
                            start = nil
                            finish()
                        })
                    .simultaneousGesture(TapGesture(count: 2).onEnded { fit() })
            }
            .accessibilityElement()
            .accessibilityLabel("Spaltenbreite")
            .accessibilityAdjustableAction { direction in
                resize(ColumnWidth.clamp(width + (direction == .increment ? 40 : -40)))
                finish()
            }
    }
}

private struct FolderColumn: View {
    let model: AppModel
    let folder: FileNode
    let sizes: ColumnSizes
    let selected: FileNode?

    /// Mehr Zeilen pro Ordner würden die Spalte träge machen.
    static let limit = 1000

    var body: some View {
        let entries = sizes.entries(of: folder)
        let shown = entries.prefix(Self.limit)
        let whole = max(1, sizes.size(of: folder))
        ScrollViewReader { proxy in
            List(selection: Binding(get: { selected?.id }, set: { id in
                // Ein Klick ins Leere behält die Auswahl, sonst fielen alle Spalten zu.
                if let node = shown.first(where: { $0.id == id }) { model.select(node) }
            })) {
                ForEach(shown) { node in
                    ColumnRow(node: node, size: sizes.size(of: node), whole: whole, opens: model.listsContents(node))
                        // Ein Klick auf den schon gewählten Ordner schließt die Spalten dahinter.
                        .simultaneousGesture(TapGesture().onEnded { model.select(node) })
                }
                if entries.count > Self.limit {
                    Text("\((entries.count - Self.limit).formatted()) kleinere Objekte ausgeblendet")
                        .foregroundStyle(.secondary)
                }
            }
            .contextMenu(forSelectionType: ObjectIdentifier.self) { ids in
                if let node = shown.first(where: { ids.contains($0.id) }) { NodeMenu(model: model, node: node) }
            }
            .onKeyPress(.space) { model.togglePreview() ? .handled : .ignored }
            .onChange(of: selected?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .overlay {
                if entries.isEmpty {
                    Text(model.highlightedKind == nil ? String(localized: "Leerer Ordner")
                                                      : String(localized: "Keine passenden Dateien in diesem Ordner."))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                }
            }
        }
        .accessibilityLabel(Text(verbatim: folder.displayName))
    }
}

private struct ColumnRow: View {
    let node: FileNode
    let size: Int64
    let whole: Int64
    let opens: Bool

    var body: some View {
        let share = min(1, Double(size) / Double(whole))
        HStack(spacing: 6) {
            Label(node.displayName, systemImage: node.symbol).lineLimit(1).truncationMode(.middle)
                .help(node.displayName)
            Spacer(minLength: 4)
            Text(size.byteText).monospacedDigit().foregroundStyle(.secondary).fixedSize()
            Capsule().fill(.quaternary)
                .overlay(alignment: .leading) { Capsule().fill(.secondary).frame(width: 32 * share) }
                .frame(width: 32, height: 5)
                .help(share.formatted(.percent.precision(.fractionLength(0...1))))
                .accessibilityHidden(true)
            Image(systemName: "chevron.right")
                .font(.caption2).foregroundStyle(.tertiary)
                .opacity(opens ? 1 : 0)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .tag(node.id)
        .id(node.id)
    }
}

/// Fußzeile unter Kacheln und Spalten: Pfad, Größe und der aktive Filter.
struct StatusLine: View {
    let model: AppModel
    let node: FileNode?
    let size: Int64?

    var body: some View {
        let kind = model.filterLabel
        HStack {
            if let folder = model.refreshing {
                ProgressView().controlSize(.small)
                Text("„\(folder)“ wird neu eingelesen …").lineLimit(1).truncationMode(.middle)
                Button("Abbrechen") { model.cancelRefresh() }
                    .buttonStyle(.link)
            } else if let kind, node == nil {
                Text("Nur \(kind)").lineLimit(1)
            } else {
                let shown = node ?? model.zoomRoot
                Text(shown?.locationText ?? "").lineLimit(1).truncationMode(.middle)
                    .help(shown?.url.path ?? "")
            }
            Spacer()
            Text(size?.byteText ?? "").monospacedDigit()
            if kind != nil {
                // Als Abbrechen-Taste wirkt Esc im ganzen Fenster.
                Button("Alle anzeigen") { model.highlightedKind = nil }
                    .buttonStyle(.link)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        // Feste Höhe, damit die Kachelansicht beim Filtern gleich groß bleibt.
        .frame(height: 28)
    }
}
