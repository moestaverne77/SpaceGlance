import SwiftUI

struct TreemapView: View {
    let model: AppModel
    /// Alle Dateien. Bleibt auch bei gewählter Dateiart erhalten, denn von hier starten die Kacheln.
    @State private var overview = TreemapLayout()
    /// Was gerade gezeigt wird: alles oder nur eine Dateiart.
    @State private var layout = TreemapLayout()
    @State private var scene = TileScene()
    /// Zählt mit jedem Übergang um eins hoch und wird dabei animiert.
    @State private var phase = 0.0
    @State private var shownKey: LayoutKey?
    @State private var hovered: FileNode?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct LayoutKey: Equatable {
        let size: CGSize
        let root: ObjectIdentifier?
        let revision: Int
        var kind: String?
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ZStack {
                    TileSceneView(scene: scene, colors: model.kindColors, phase: phase)
                    // Während des Übergangs stünde der Rahmen schon am Ziel, wo die Kachel erst ankommt.
                    if scene.movers.isEmpty { markers }
                    if model.highlightedKind != nil && layout.tiles.isEmpty {
                        Text("Keine passenden Dateien in diesem Ordner.").foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    if case .active(let point) = phase { hovered = layout.node(at: point) } else { hovered = nil }
                }
                .gesture(SpatialTapGesture().onEnded { model.select(layout.node(at: $0.location)) })
                .simultaneousGesture(TapGesture(count: 2).onEnded { zoomTowardsSelection() })
                .contextMenu {
                    if let node = hovered ?? model.selection { NodeMenu(model: model, node: node) }
                }
                .task(id: LayoutKey(size: proxy.size, root: model.zoomRoot?.id, revision: model.revision,
                                    kind: model.highlightedKind)) {
                    update(size: proxy.size)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Kachelansicht der Speicherbelegung. Die Seitenleiste zeigt dieselben Einträge als Liste.")

            Divider()
            statusLine
        }
    }

    private func update(size: CGSize) {
        hovered = nil
        let key = LayoutKey(size: size, root: model.zoomRoot?.id, revision: model.revision, kind: model.highlightedKind)
        let bounds = CGRect(origin: .zero, size: size)
        var previous = shownKey
        previous?.kind = key.kind
        // Nur ein Wechsel der Dateiart wird animiert, nicht das Ziehen am Fenster oder ein anderer Ordner.
        let onlyKindChanged = previous == key && shownKey != key
        shownKey = key

        guard let root = model.zoomRoot else {
            overview = TreemapLayout()
            layout = overview
            scene = TileScene()
            return
        }
        if !onlyKindChanged {
            overview = TreemapLayout.make(root: root, in: bounds, openedPackages: model.openedPackages)
        }
        let old = layout
        if let kind = key.kind {
            layout = TreemapLayout.make(root: root, kind: kind, in: bounds)
        } else {
            layout = overview
        }

        let layer = TileLayer(tiles: layout.tiles, isFiltered: key.kind != nil)
        guard onlyKindChanged, let from = scene.layers.last else {
            scene = TileScene(layers: [layer], start: phase)
            return
        }

        var movers: [Mover] = []
        if !reduceMotion {
            // Pakete bewegen sich als Ganzes, ihr Inhalt erscheint am Ziel.
            // Von einer Dateiart zur nächsten: Die alten Kacheln kehren heim, während die neuen wachsen.
            let switching = from.isFiltered && layer.isFiltered
            if from.isFiltered {
                movers += old.groups.prefix(Mover.limit).compactMap { tile in
                    overview.nearestFrame(of: tile.node).map {
                        Mover(node: tile.node, from: tile.rect, to: $0, fades: switching)
                    }
                }
            }
            if layer.isFiltered {
                movers += layout.groups.prefix(Mover.limit).compactMap { tile in
                    overview.nearestFrame(of: tile.node).map {
                        Mover(node: tile.node, from: $0, to: tile.rect, fades: false)
                    }
                }
            }
        }
        let next = TileScene(layers: [from, layer], movers: movers, start: phase)
        scene = next
        withAnimation(.easeInOut(duration: reduceMotion ? 0.25 : 0.55)) {
            phase += 1
        } completion: {
            // Nur aufräumen, wenn inzwischen kein neuer Übergang läuft.
            if scene.start == next.start { scene = TileScene(layers: [layer], start: phase) }
        }
    }

    private var markers: some View {
        Canvas { context, _ in
            if let node = model.selection, let rect = layout.frames[node.id] {
                let path = Path(rect.insetBy(dx: 1, dy: 1))
                context.stroke(path, with: .color(.black), lineWidth: 4)
                context.stroke(path, with: .color(.white), lineWidth: 2)
            }
            if let node = hovered, let rect = layout.frames[node.id] {
                context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(.white), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }

    private var statusLine: some View {
        let kind = model.kinds.first { $0.id == model.highlightedKind }
        let node = hovered ?? model.selection
        return HStack {
            if let kind, node == nil {
                Text("Nur \(kind.label)").lineLimit(1)
            } else {
                Text((node ?? model.zoomRoot)?.url.path ?? "").lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text((node?.size ?? (kind == nil ? model.zoomRoot?.size : layout.total))?.byteText ?? "").monospacedDigit()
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

    /// Doppelklick: eine Ebene tiefer in Richtung der angeklickten Datei.
    private func zoomTowardsSelection() {
        guard let node = hovered, let root = model.zoomRoot else { return }
        let chain = [node] + node.ancestors
        guard let index = chain.firstIndex(where: { $0 === root }), index > 0 else { return }
        let child = chain[index - 1]
        if model.showsContents(child) { model.zoom(to: child) }
    }
}
