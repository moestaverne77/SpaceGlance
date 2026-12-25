import CryptoKit
import Foundation

/// Findet Dateien mit genau gleichem Inhalt.
enum Duplicates {
    struct File: Identifiable, Sendable, Hashable {
        let url: URL
        let size: Int64
        let modified: Date
        let created: Date
        var id: URL { url }
    }

    struct Group: Identifiable, Sendable {
        let id: String              // Prüfsumme des Inhalts
        var files: [File]           // die älteste zuerst
        var size: Int64 { files.first?.size ?? 0 }
        /// Was frei wird, wenn nur eine Datei bleibt.
        var waste: Int64 { size * Int64(max(0, files.count - 1)) }
    }

    /// Kleinere Dateien bringen kaum Platz, würden die Suche aber stark verlängern.
    static let minimumSize: Int64 = 1_000_000

    /// Hier liegen Dateien von macOS und Programmen. Kopien sind dort Absicht.
    private static let systemFolders: Set<String> = [
        "/System", "/Library", "/Applications", "/bin", "/sbin", "/usr", "/private", "/opt", "/cores"
    ]

    private static func isExcluded(_ name: String, path: String) -> Bool {
        if name.hasPrefix(".") || systemFolders.contains(path) { return true }
        let parts = path.split(separator: "/")
        return parts.count == 3 && parts[0] == "Users" && parts[2] == "Library"
    }

    /// Dateien aus dem eingelesenen Baum, die in Frage kommen. Pakete bleiben außen vor. APFS-Kopien und feste
    /// Verknüpfungen fallen von selbst weg: Der Scanner rechnet ihnen keinen eigenen Platz zu.
    static func candidates(in root: FileNode, minimum: Int64 = minimumSize) -> [URL] {
        var result: [URL] = []
        var stack = [(node: root, path: root.url.path)]
        while let (folder, path) = stack.popLast() {
            guard folder.isDirectory, !folder.isPackage else { continue }
            for child in folder.children where child.size >= minimum {
                let childPath = path == "/" ? "/" + child.name : path + "/" + child.name
                if isExcluded(child.name, path: childPath) { continue }
                if child.isDirectory {
                    stack.append((child, childPath))
                } else {
                    result.append(URL(fileURLWithPath: childPath, isDirectory: false))
                }
            }
        }
        return result
    }

    /// Der jetzige Stand auf der Festplatte. nil bei Verknüpfungen und Dateien, die nur in der Cloud liegen.
    static func file(at url: URL) -> File? {
        var info = stat()
        let dataless: UInt32 = 0x4000_0000      // SF_DATALESS: Lesen würde die Datei erst herunterladen
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_flags & dataless == 0 else { return nil }
        func date(_ time: timespec) -> Date {
            Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1e9)
        }
        return File(url: url, size: Int64(info.st_size), modified: date(info.st_mtimespec), created: date(info.st_birthtimespec))
    }

    /// Vergleicht erst die Größe, dann Anfang und Ende und nur bei Gleichstand den ganzen Inhalt.
    /// `progress` bekommt einen Wert von 0 bis 1.
    static func find(_ urls: [URL], progress: (Double) -> Void = { _ in }) throws -> [Group] {
        var bySize: [Int64: [File]] = [:]
        for url in urls {
            try Task.checkCancellation()
            if let file = file(at: url), file.size > 0 { bySize[file.size, default: []].append(file) }
        }

        var suspects: [[File]] = []
        for files in bySize.values where files.count > 1 {
            var byEdges: [String: [File]] = [:]
            for file in files {
                try Task.checkCancellation()
                if let key = try checksum(of: file, whole: false) { byEdges[key, default: []].append(file) }
            }
            suspects += byEdges.values.filter { $0.count > 1 }
        }

        let total = suspects.joined().reduce(0) { $0 + $1.size }
        var read: Int64 = 0
        var groups: [Group] = []
        for files in suspects {
            var byContent: [String: [File]] = [:]
            for file in files {
                let before = read
                if let key = try checksum(of: file, whole: true, advance: { bytes in
                    read += bytes
                    progress(Double(read) / Double(max(1, total)))
                }) { byContent[key, default: []].append(file) }
                read = before + file.size
            }
            for (key, same) in byContent where same.count > 1 {
                groups.append(Group(id: key, files: same.sorted {
                    ($0.created, $0.url.path.count, $0.url.path) < ($1.created, $1.url.path.count, $1.url.path)
                }))
            }
        }
        return groups.sorted { ($0.waste, $0.id) > ($1.waste, $1.id) }
    }

    /// nil, wenn die Datei nicht lesbar ist. Sie gilt dann nie als Dublette.
    private static func checksum(of file: File, whole: Bool, advance: (Int64) -> Void = { _ in }) throws -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file.url) else { return nil }
        defer { try? handle.close() }
        // Nicht den Dateicache von macOS mit Gigabytes füllen, die niemand mehr braucht.
        _ = fcntl(handle.fileDescriptor, F_NOCACHE, 1)
        var hash = SHA256()
        do {
            if whole {
                var length: Int64 = 0
                while true {
                    try Task.checkCancellation()
                    let count = try autoreleasepool { () -> Int in
                        guard let data = try handle.read(upToCount: 4 << 20) else { return 0 }
                        hash.update(data: data)
                        return data.count
                    }
                    if count == 0 { break }
                    length += Int64(count)
                    advance(Int64(count))
                }
                // Während des Lesens verändert
                guard length == file.size else { return nil }
            } else {
                let edge = 64 << 10
                hash.update(data: try handle.read(upToCount: edge) ?? Data())
                if file.size > Int64(edge) {
                    try handle.seek(toOffset: UInt64(max(Int64(edge), file.size - Int64(edge))))
                    hash.update(data: try handle.read(upToCount: edge) ?? Data())
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Was von der Auswahl wirklich gelöscht werden darf: Von jeder Gruppe muss mindestens eine
    /// nicht ausgewählte Datei noch unverändert da sein, und die ausgewählte ebenfalls.
    static func removable(_ chosen: Set<URL>, in groups: [Group]) -> [URL] {
        groups.flatMap { group -> [URL] in
            func unchanged(_ file: File) -> Bool { Duplicates.file(at: file.url) == file }
            guard group.files.contains(where: { !chosen.contains($0.url) && unchanged($0) }) else { return [] }
            return group.files.filter { chosen.contains($0.url) && unchanged($0) }.map(\.url)
        }
    }
}
