import SwiftUI

/// Ein fertig gezeichnetes Bild aller Kacheln.
struct TileLayer: Identifiable {
    let id = UUID()
    let tiles: [Tile]
    let isFiltered: Bool
}

/// Eine Kachel, die sich beim Wechsel der Dateiart bewegt.
struct Mover {
    /// So viele große Kacheln bewegen sich einzeln, die übrigen werden nur eingeblendet.
    static let limit = 1200

    let node: FileNode
    let from: CGRect
    let to: CGRect
    let fades: Bool

    func rect(at progress: CGFloat) -> CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        return CGRect(x: mix(from.minX, to.minX), y: mix(from.minY, to.minY),
                      width: mix(from.width, to.width), height: mix(from.height, to.height))
    }
}

/// Im Ruhezustand ein Bild, während eines Übergangs das alte und das neue samt beweglichen Kacheln.
struct TileScene {
    var layers: [TileLayer] = []
    var movers: [Mover] = []
    /// Stand der Phase, bei dem der Übergang begann.
    var start = 0.0
}

/// Zeichnet die Kacheln. SwiftUI ruft die Ansicht während eines Übergangs für jedes Bild neu auf.
struct TileSceneView: View, Animatable {
    let scene: TileScene
    let colors: [String: Color]
    var phase: Double

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    private var progress: Double { min(1, max(0, phase - scene.start)) }

    var body: some View {
        ZStack {
            // Gleiche Kennung vor, während und nach dem Übergang: Jedes Bild wird nur einmal gezeichnet.
            ForEach(scene.layers) { layer in
                TilesCanvas(id: layer.id, tiles: layer.tiles, colors: colors)
                    .equatable()
                    .opacity(opacity(of: layer))
                    .transition(.identity)
            }
            if !scene.movers.isEmpty {
                Canvas { context, _ in
                    for mover in scene.movers {
                        context.opacity = mover.fades ? 1 - progress : 1
                        TilesCanvas.draw(mover.node, in: mover.rect(at: progress), colors: colors, context: context)
                    }
                }
                .transition(.identity)
            }
        }
    }

    private func opacity(of layer: TileLayer) -> Double {
        guard scene.layers.count > 1 else { return 1 }
        func ramp(_ start: Double, _ end: Double) -> Double { min(1, max(0, (progress - start) / (end - start))) }
        let isOld = layer.id == scene.layers.first?.id
        if scene.movers.isEmpty { return isOld ? 1 - progress : progress }
        if isOld { return 1 - ramp(0, layer.isFiltered ? 0.2 : 0.6) }
        // Das gefilterte Bild erst zeigen, wenn die Kacheln fast an ihrem Platz sind.
        // Nie ganz unsichtbar, damit es rechtzeitig fertig gezeichnet ist.
        return max(0.01, layer.isFiltered ? ramp(0.8, 1) : ramp(0.3, 1))
    }
}

/// Eigene Ansicht, damit beim Überfahren mit der Maus nicht alle Kacheln neu gezeichnet werden.
struct TilesCanvas: View, Equatable {
    let id: UUID
    let tiles: [Tile]
    let colors: [String: Color]

    /// Jede neue Aufteilung bekommt eine neue Kennung, auch wenn sich nur Farben ändern.
    nonisolated static func == (a: TilesCanvas, b: TilesCanvas) -> Bool { a.id == b.id }

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, _ in
            for tile in tiles { Self.draw(tile.node, in: tile.rect, colors: colors, context: context) }
        }
    }

    nonisolated static func draw(_ node: FileNode, in rect: CGRect, colors: [String: Color], context: GraphicsContext) {
        // Ordner in einem Paket tragen dessen Art und damit auch dessen Farbe.
        let isFolder = node.isDirectory && !node.isPackage && node.kindKey.isEmpty
        let path = Path(rect)
        context.fill(path, with: .color(isFolder ? .gray : (colors[node.kindKey] ?? .gray)))
        // Leichte Wölbung, damit sich benachbarte Kacheln gleicher Farbe abheben.
        context.fill(path, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.4)]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY),
            endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
    }
}
