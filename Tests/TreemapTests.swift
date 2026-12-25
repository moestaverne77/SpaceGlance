import CoreGraphics
import Foundation
import SQLite3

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
    _ = add("innen.dmg", 300, to: app)
    _ = add("daten", 100, to: app)

    let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
    var failed = 0
    func expect(_ ok: Bool, line: Int = #line) { if !ok { failed += 1; print("Treemap, Zeile \(line)") } }

    let images = TreemapLayout.make(root: root, in: bounds) { $0 == "dmg" }
    expect(images.groups.map(\.node.name) == ["a.dmg", "b.DMG"])
    expect(images.tiles.count == 2)      // der Inhalt des Pakets zählt nicht dazu
    expect(images.total == 400)
    expect(abs(images.tiles.reduce(0) { $0 + $1.rect.width * $1.rect.height } - 20_000) < 1)
    let rect = images.frames[large.id] ?? .zero
    expect(abs(rect.width * rect.height - 15_000) < 1)

    func names(_ kind: String) -> [String] {
        TreemapLayout.make(root: root, in: bounds) { $0 == kind }.tiles.map(\.node.name)
    }
    expect(names("") == ["ohne"])
    expect(names("xyz").isEmpty)

    // Pakete bewegen sich als Ganzes und zeigen ihre einzelnen Dateien.
    let apps = TreemapLayout.make(root: root, in: bounds) { $0 == "app" }
    expect(apps.groups.map(\.node.name) == ["Spiel.app"])
    expect(Set(apps.tiles.map(\.node.name)) == ["innen.dmg", "daten"])
    expect(apps.frames[app.id] == bounds)

    let all = TreemapLayout.make(root: root, in: bounds, openedPackages: [])
    expect(all.tiles.contains { $0.node === app } && !all.tiles.contains { $0.node.name == "innen.dmg" })

    // Spaltenansicht: Mit Filter zählt nur, was passt, und das Größte steht oben.
    let plain = ColumnSizes(root: root, matching: nil)
    expect(plain.size(of: folder) == 600 && plain.entries(of: root).count == 2)
    let images2 = ColumnSizes(root: root) { $0 == "dmg" }
    expect(images2.size(of: root) == 400 && images2.size(of: app) == 0)
    expect(images2.entries(of: root).map(\.name) == ["Ordner"])
    expect(images2.entries(of: folder).map(\.name) == ["a.dmg", "b.DMG"])
    let apps2 = ColumnSizes(root: root) { $0 == "app" }
    expect(apps2.size(of: root) == 400 && apps2.entries(of: app).count == 2)
    let bare = ColumnSizes(root: root) { $0 == "" }
    expect(bare.size(of: root) == 200 && bare.entries(of: folder).map(\.name) == ["ohne"])

    // Zu kleine Dateien hinterlassen kein Loch, ihre Fläche gehört dem Ordner.
    let crowded = FileNode(name: "Voll", isDirectory: true)
    _ = add("groß", 100_000, to: crowded)
    for index in 0..<100_000 { _ = add("\(index)", 1, to: crowded) }
    crowded.size = 200_000
    let full = TreemapLayout.make(root: crowded, in: bounds, openedPackages: [])
    expect(abs(full.tiles.reduce(0) { $0 + $1.rect.width * $1.rect.height } - 20_000) < 1)
    expect(full.tiles.contains { $0.node === crowded } && full.frames[crowded.id] == bounds)

    let uuid = "0A1B2C3D-1111-2222-3333-ABCDEF012345"
    expect(PhotoLibrary.uuid(path: ["originals", "0", uuid + ".heic"]) == uuid)
    expect(PhotoLibrary.uuid(path: ["originals", "0", uuid + "_3.mov"]) == uuid)
    expect(PhotoLibrary.uuid(path: ["resources", "derivatives", "0", uuid + "_1_105_c.jpeg"]) == nil)
    expect(PhotoLibrary.uuid(path: ["originals", "0", "Photos.sqlite"]) == nil)
    expect(PhotoLibrary.uuid(path: ["originals", "0", uuid + "\" & x.heic"]) == nil)
    let library = URL(fileURLWithPath: "/Users/x/Pictures/A.photoslibrary")
    expect(PhotoLibrary.contains(library, URL(fileURLWithPath: "/System/Volumes/Data/Users/x/Pictures/A.photoslibrary/originals/0/a.heic")))
    expect(!PhotoLibrary.contains(library, URL(fileURLWithPath: "/Users/x/Pictures/B.photoslibrary/originals/0/a.heic")))

    let day: TimeInterval = 24 * 3600
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    expect(PhotoLibrary.stillKept([now - 31 * day, now - 29 * day, now], now: now).count == 2)
    expect(photosTrashWorks())
    return failed
}

/// Legt eine kleine Mediathek mit einem gelöschten und einem behaltenen Foto an.
private func photosTrashWorks() -> Bool {
    let manager = FileManager.default
    let pictures = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? manager.removeItem(at: pictures) }
    let library = pictures.appendingPathComponent("Test.photoslibrary")
    for folder in ["database", "originals/0"] {
        try? manager.createDirectory(at: library.appendingPathComponent(folder), withIntermediateDirectories: true)
    }
    for name in ["weg.heic", "weg_3.mov", "da.heic"] {
        try? Data(repeating: 1, count: 8192).write(to: library.appendingPathComponent("originals/0/" + name))
    }
    var database: OpaquePointer?
    // Bleibt offen wie bei laufender Fotos-App, damit die Zeilen noch in der WAL-Datei stehen.
    defer { sqlite3_close(database) }
    guard sqlite3_open(library.appendingPathComponent("database/Photos.sqlite").path, &database) == SQLITE_OK,
          sqlite3_exec(database, """
            PRAGMA journal_mode=WAL;
            CREATE TABLE ZASSET (Z_PK INTEGER PRIMARY KEY, ZDIRECTORY TEXT, ZFILENAME TEXT, ZTRASHEDSTATE INTEGER);
            INSERT INTO ZASSET VALUES (1, '0', 'weg.heic', 1), (2, '0', 'da.heic', 0);
            """, nil, nil, nil) == SQLITE_OK else { print("Testdatenbank ließ sich nicht anlegen"); return false }
    let item = PhotosTrash.read(library)
    if item?.count != 1 || item?.size != 16384 { print("Zuletzt gelöscht: \(String(describing: item))") }
    return item?.count == 1 && item?.size == 16384 && PhotosTrash.read(pictures) == nil
}
