import Foundation
import SQLite3

/// Liest, was in Fotos unter "Zuletzt gelöscht" liegt.
///
/// Apple bietet dafür keine Schnittstelle an. Gelesen wird deshalb eine Kopie der Datenbank, nie die Mediathek
/// selbst. Ändert Apple deren Aufbau, liefert das hier nil und die App zeigt nur den einfachen Hinweis.
enum PhotosTrash {
    struct Item: Identifiable, Sendable {
        let library: URL
        let count: Int
        /// Platz der Originale auf diesem Mac. Vorschaubilder kommen noch dazu.
        let size: Int64
        var id: URL { library }
        var name: String { library.deletingPathExtension().lastPathComponent }
    }

    /// nil, wenn sich keine Mediathek lesen ließ. Leer, wenn überall nichts gelöscht ist.
    static func find(pictures: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures"))
        -> [Item]? {
        let entries = (try? FileManager.default.contentsOfDirectory(at: pictures, includingPropertiesForKeys: nil)) ?? []
        var libraries = entries.filter { $0.pathExtension.lowercased() == "photoslibrary" }
        if let system = PhotoLibrary.systemLibrary(),
           !libraries.contains(where: { PhotoLibrary.plain($0) == PhotoLibrary.plain(system) }) {
            libraries.append(system)
        }
        let items = libraries.compactMap(read)
        return items.isEmpty ? nil : items.filter { $0.count > 0 }.sorted { $0.size > $1.size }
    }

    static func read(_ library: URL) -> Item? {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        guard (try? manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])) != nil else { return nil }
        defer { try? manager.removeItem(at: folder) }

        // Ein APFS-Klon belegt keinen Platz und ist sofort fertig. Geht das nicht, etwa auf einer
        // anderen Festplatte, wird nicht gelesen: Die Datenbank kann mehrere Gigabyte groß sein.
        let source = library.appendingPathComponent("database/Photos.sqlite").path
        let copy = folder.appendingPathComponent("Photos.sqlite").path
        guard clonefile(source, copy, 0) == 0 else { return nil }
        // Die neuesten Änderungen stehen in der WAL-Datei.
        if manager.fileExists(atPath: source + "-wal"), clonefile(source + "-wal", copy + "-wal", 0) != 0 { return nil }

        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open_v2(copy, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { return nil }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let query = "SELECT ZDIRECTORY, ZFILENAME FROM ZASSET WHERE ZTRASHEDSTATE = 1"
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else { return nil }

        let originals = library.appendingPathComponent("originals")
        var count = 0
        var size: Int64 = 0
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            count += 1
            if let directory = sqlite3_column_text(statement, 0), let name = sqlite3_column_text(statement, 1) {
                let file = originals.appendingPathComponent(String(cString: directory))
                    .appendingPathComponent(String(cString: name))
                size += allocated(file)
                // Das Video eines Live Photos liegt daneben.
                size += allocated(URL(fileURLWithPath: file.deletingPathExtension().path + "_3.mov"))
            }
            step = sqlite3_step(statement)
        }
        return step == SQLITE_DONE ? Item(library: library, count: count, size: size) : nil
    }

    private static func allocated(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
    }
}
