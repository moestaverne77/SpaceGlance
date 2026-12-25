import Foundation

/// Größen für die Spaltenansicht. Mit einem Filter zählt in jedem Ordner nur, was dazu passt.
struct ColumnSizes {
    private var matching: ((String) -> Bool)?
    private var folders: [ObjectIdentifier: Int64] = [:]

    init() {}

    init(root: FileNode, matching: ((String) -> Bool)?) {
        self.matching = matching
        guard let matching else { return }
        var order: [FileNode] = []
        var stack = [root]
        while let node = stack.popLast() {
            guard Self.isFolder(node) else { continue }
            order.append(node)
            stack.append(contentsOf: node.children)
        }
        // Rückwärts sind Unterordner fertig, bevor ihr Elternordner an der Reihe ist.
        for folder in order.reversed() {
            folders[folder.id] = folder.children.reduce(0) { sum, child in
                sum + (folders[child.id] ?? (Self.isFolder(child) || !matching(child.kindKey) ? 0 : child.size))
            }
        }
    }

    /// Ordner außerhalb von Paketen. In einem Paket trägt auch jeder Ordner die Art des Pakets.
    private static func isFolder(_ node: FileNode) -> Bool {
        node.isDirectory && !node.isPackage && node.kindKey.isEmpty
    }

    func size(of node: FileNode) -> Int64 {
        guard let matching else { return node.size }
        if let size = folders[node.id] { return size }
        return !Self.isFolder(node) && matching(node.kindKey) ? node.size : 0
    }

    /// Inhalt eines Ordners, das Größte zuerst.
    func entries(of folder: FileNode) -> [FileNode] {
        guard matching != nil else { return folder.children }
        return folder.children.map { ($0, size(of: $0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
