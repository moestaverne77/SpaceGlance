import SwiftUI

/// Ordner als Spalten nebeneinander wie im Finder, in jeder Spalte das Größte oben.
struct ColumnsView: View {
    let model: AppModel
    @State private var sizes = ColumnSizes()
    @FocusState private var focused: ObjectIdentifier?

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
                                .frame(width: 280)
                                .id(index)
                            Divider()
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

private struct FolderColumn: View {
    let model: AppModel
    let folder: FileNode
    let sizes: ColumnSizes
    let selected: FileNode?

    /// Mehr Zeilen pro Ordner würden die Spalte träge machen.
    private static let limit = 1000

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
            if let kind, node == nil {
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
