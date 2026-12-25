import CoreGraphics
import Foundation

/// Wird aus LeftoversTests aufgerufen.
func treemapTests() -> Int {
    func add(_ name: String, _ size: Int64, to parent: FileNode, directory: Bool = false, package: Bool = false) -> FileNode {
        let node = FileNode(name: name, isDirectory: directory, isPackage: package, parent: parent)
        node.size = size
        parent.children.append(node)
        return node
    }
    let root = FileNode(name: "Test", isDirectory: true)
    root.size = 1000
    let folder = add("Ordner", 600, to: root, directory: true)
    let app = add("Spiel.app", 400, to: root, directory: true, package: true)
    let large = add("a.dmg", 300, to: folder)
    _ = add("b.DMG", 100, to: folder)
    _ = add("ohne", 200, to: folder)
    _ = add("innen.dmg", 400, to: app)

    let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
    var failed = 0
    func expect(_ ok: Bool, line: Int = #line) { if !ok { failed += 1; print("Treemap, Zeile \(line)") } }

    let images = TreemapLayout.make(root: root, kind: "dmg", in: bounds, openedPackages: [])
    expect(images.tiles.map(\.node.name) == ["a.dmg", "b.DMG"])      // der Inhalt des Pakets zählt nicht dazu
    expect(images.total == 400)
    expect(abs(images.tiles.reduce(0) { $0 + $1.rect.width * $1.rect.height } - 20_000) < 1)
    let rect = images.frames[large.id] ?? .zero
    expect(abs(rect.width * rect.height - 15_000) < 1)

    expect(TreemapLayout.make(root: root, kind: "", in: bounds, openedPackages: []).tiles.map(\.node.name) == ["ohne"])
    expect(TreemapLayout.make(root: root, kind: "app", in: bounds, openedPackages: []).tiles.map(\.node.name) == ["Spiel.app"])
    expect(TreemapLayout.make(root: root, kind: "app", in: bounds, openedPackages: [app.id]).tiles.map(\.node.name) == ["innen.dmg"])
    expect(TreemapLayout.make(root: root, kind: "xyz", in: bounds, openedPackages: []).tiles.isEmpty)
    return failed
}
