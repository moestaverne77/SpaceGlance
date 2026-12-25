import CoreGraphics
import Foundation

struct Tile {
    let node: FileNode
    let rect: CGRect
}

struct TreemapLayout {
    var tiles: [Tile] = []
    /// Fläche jedes gezeichneten Eintrags, auch der Ordner (für die Auswahlmarkierung).
    var frames: [ObjectIdentifier: CGRect] = [:]

    /// Wenn nur eine Dateiart gezeigt wird: ihre Dateien und Pakete, Pakete als Ganzes. Absteigend nach Größe.
    var groups: [Tile] = []
    /// Summe der gezeigten Dateiart, wenn nur eine gezeigt wird.
    var total: Int64 = 0

    /// Die Fläche des Eintrags oder, wenn er zu klein zum Zeichnen war, die seines nächsten Ordners.
    func nearestFrame(of node: FileNode) -> CGRect? {
        var current: FileNode? = node
        while let candidate = current {
            if let rect = frames[candidate.id] { return rect }
            current = candidate.parent
        }
        return nil
    }

    func node(at point: CGPoint) -> FileNode? { tiles.first { $0.rect.contains(point) }?.node }

    /// Ordner, die kleiner als das sind, werden als eine Kachel gezeichnet.
    private static let minSide: CGFloat = 4

    static func make(root: FileNode, in bounds: CGRect, openedPackages: Set<ObjectIdentifier>) -> TreemapLayout {
        var layout = TreemapLayout()
        layout.fill([Tile(node: root, rect: bounds)]) { openedPackages.contains($0.id) }
        return layout
    }

    /// Unterteilt Ordner in ihren Inhalt, Pakete nur, wenn `opens` zustimmt.
    private mutating func fill(_ start: [Tile], opens: (FileNode) -> Bool) {
        var stack = start
        while let tile = stack.popLast() {
            frames[tile.node.id] = tile.rect
            let small = min(tile.rect.width, tile.rect.height) < Self.minSide
            if tile.node.isDirectory && !small && tile.node.size > 0 && (!tile.node.isPackage || opens(tile.node)) {
                let (parts, rest) = Self.squarify(tile.node.children, size: tile.node.size, in: tile.rect)
                stack.append(contentsOf: parts)
                // Was für einzelne Kacheln zu klein war, steht als Rest für den Ordner. Sonst blieben hier Löcher.
                if rest.width > 0.5 && rest.height > 0.5 { tiles.append(Tile(node: tile.node, rect: rest)) }
            } else {
                tiles.append(tile)
            }
        }
    }

    /// Nur die Dateien bestimmter Arten, ohne Ordner dazwischen. Sie füllen zusammen die ganze Fläche.
    /// Pakete dieser Arten zeigen ihre einzelnen Dateien.
    static func make(root: FileNode, in bounds: CGRect, matching: (String) -> Bool) -> TreemapLayout {
        var layout = TreemapLayout()
        var matches: [FileNode] = []
        var stack = [root]
        while let node = stack.popLast() {
            if node.isDirectory && !node.isPackage {
                stack.append(contentsOf: node.children)
            } else if node.size > 0 && matching(node.kindKey) {
                matches.append(node)
                layout.total += node.size
            }
        }
        // Was kleiner als 3 × 3 Punkte würde, wäre nicht erkennbar und würde das Zeichnen nur bremsen.
        let smallest = Double(layout.total) * 9 / max(1, Double(bounds.width * bounds.height))
        let visible = matches.filter { Double($0.size) >= smallest }.sorted { $0.size > $1.size }
        guard !visible.isEmpty else { return layout }
        layout.groups = squarify(visible, size: visible.reduce(0) { $0 + $1.size }, in: bounds).tiles
        layout.fill(layout.groups) { _ in true }
        return layout
    }

    /// "Squarified Treemap" nach Bruls, Huizing und van Wijk. `nodes` ist absteigend nach Größe sortiert.
    /// `rest` ist die Fläche der Einträge, die zu klein zum Zeichnen sind.
    private static func squarify(_ nodes: [FileNode], size: Int64, in rect: CGRect) -> (tiles: [Tile], rest: CGRect) {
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
        return (result, free)
    }
}
