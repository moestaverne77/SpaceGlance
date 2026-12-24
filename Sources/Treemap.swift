import SwiftUI

struct Tile {
    let node: FileNode
    let rect: CGRect
}

struct TreemapLayout {
    var tiles: [Tile] = []
    /// Fläche jedes gezeichneten Eintrags, auch der Ordner (für die Auswahlmarkierung).
    var frames: [ObjectIdentifier: CGRect] = [:]

    func node(at point: CGPoint) -> FileNode? { tiles.first { $0.rect.contains(point) }?.node }

    /// Ordner, die kleiner als das sind, werden als eine Kachel gezeichnet.
    private static let minSide: CGFloat = 4

    static func make(root: FileNode, in bounds: CGRect, openedPackages: Set<ObjectIdentifier>) -> TreemapLayout {
        var layout = TreemapLayout()
        var stack = [Tile(node: root, rect: bounds)]
        while let tile = stack.popLast() {
            layout.frames[tile.node.id] = tile.rect
            let small = min(tile.rect.width, tile.rect.height) < minSide
            let open = !tile.node.isPackage || openedPackages.contains(tile.node.id)
            if tile.node.isDirectory && open && !small && tile.node.size > 0 {
                stack.append(contentsOf: squarify(tile.node.children, size: tile.node.size, in: tile.rect))
            } else {
                layout.tiles.append(tile)
            }
        }
        return layout
    }

    /// "Squarified Treemap" nach Bruls, Huizing und van Wijk. `nodes` ist absteigend nach Größe sortiert.
    private static func squarify(_ nodes: [FileNode], size: Int64, in rect: CGRect) -> [Tile] {
        let scale = Double(rect.width * rect.height) / Double(size)
        var free = rect
        var result: [Tile] = []
        var start = 0

        while start < nodes.count {
            let side = Double(min(free.width, free.height))
            let largest = Double(nodes[start].size) * scale
            // Was kleiner als ein Bildpunkt wäre, wird nicht mehr gezeichnet.
            if side <= 0 || largest < 1 { break }

            var end = start
            var sum = 0.0
            var worst = Double.infinity
            while end < nodes.count {
                let area = Double(nodes[end].size) * scale
                if area <= 0 { break }
                let total = sum + area
                let ratio = max(side * side * largest / (total * total), total * total / (side * side * area))
                if ratio > worst { break }
                worst = ratio
                sum = total
                end += 1
            }

            let thickness = CGFloat(sum / side)
            let column = free.width >= free.height
            var offset: CGFloat = 0
            for node in nodes[start..<end] {
                let length = CGFloat(Double(node.size) * scale) / thickness
                let tileRect = column
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness)
                result.append(Tile(node: node, rect: tileRect))
                offset += length
            }
            if column {
                free.origin.x += thickness
                free.size.width = max(0, free.width - thickness)
            } else {
                free.origin.y += thickness
                free.size.height = max(0, free.height - thickness)
            }
            start = end
        }
        return result
    }
}

struct TreemapView: View {
    let model: AppModel
    @State private var layout = TreemapLayout()
    @State private var hovered: FileNode?

    private struct LayoutKey: Equatable {
        let size: CGSize
        let root: ObjectIdentifier?
        let revision: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ZStack {
                    TilesCanvas(tiles: layout.tiles, colors: model.kindColors,
                                highlightedKind: model.highlightedKind, revision: model.revision)
                    markers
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
                .task(id: LayoutKey(size: proxy.size, root: model.zoomRoot?.id, revision: model.revision)) {
                    hovered = nil
                    if let root = model.zoomRoot {
                        layout = TreemapLayout.make(root: root, in: CGRect(origin: .zero, size: proxy.size),
                                                    openedPackages: model.openedPackages)
                    } else {
                        layout = TreemapLayout()
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Kachelansicht der Speicherbelegung. Die Seitenleiste zeigt dieselben Einträge als Liste.")

            Divider()
            statusLine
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
        let node = hovered ?? model.selection ?? model.zoomRoot
        return HStack {
            Text(node?.url.path ?? "").lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(node?.size.byteText ?? "").monospacedDigit()
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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

/// Eigene Ansicht, damit beim Überfahren mit der Maus nicht alle Kacheln neu gezeichnet werden.
private struct TilesCanvas: View {
    let tiles: [Tile]
    let colors: [String: Color]
    let highlightedKind: String?
    let revision: Int

    var body: some View {
        Canvas { context, _ in
            for tile in tiles {
                let isFolder = tile.node.isDirectory && !tile.node.isPackage
                var color = isFolder ? Color.gray : (colors[tile.node.kindKey] ?? .gray)
                if let highlightedKind, isFolder || tile.node.kindKey != highlightedKind {
                    color = Color.gray.opacity(0.25)
                }
                let path = Path(tile.rect)
                context.fill(path, with: .color(color))
                // Leichte Wölbung, damit sich benachbarte Kacheln gleicher Farbe abheben.
                context.fill(path, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.4)]),
                    startPoint: CGPoint(x: tile.rect.minX, y: tile.rect.minY),
                    endPoint: CGPoint(x: tile.rect.maxX, y: tile.rect.maxY)))
            }
        }
    }
}
