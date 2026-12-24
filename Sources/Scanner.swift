import Foundation

/// Ein Eintrag im eingelesenen Verzeichnisbaum.
/// Der Baum wird im Hintergrund aufgebaut und danach nur noch auf dem Hauptthread geändert.
final class FileNode: Identifiable, @unchecked Sendable {
    let name: String
    let url: URL
    let isDirectory: Bool
    var size: Int64
    var fileCount: Int
    var children: [FileNode] = []
    weak var parent: FileNode?

    var id: ObjectIdentifier { ObjectIdentifier(self) }

    init(name: String, url: URL, isDirectory: Bool, size: Int64 = 0, parent: FileNode? = nil) {
        self.name = name
        self.url = url
        self.isDirectory = isDirectory
        self.size = size
        self.fileCount = isDirectory ? 0 : 1
        self.parent = parent
    }

    /// Dateiendung in Kleinbuchstaben; leer bei Ordnern und Dateien ohne Endung.
    var fileExtension: String { isDirectory ? "" : url.pathExtension.lowercased() }

    /// Alle übergeordneten Ordner, der nächste zuerst.
    var ancestors: [FileNode] {
        var result: [FileNode] = []
        var node = parent
        while let current = node { result.append(current); node = current.parent }
        return result
    }

    func isInside(_ other: FileNode) -> Bool { self === other || ancestors.contains { $0 === other } }
}

struct ScanProgress: Sendable {
    var files = 0
    var bytes: Int64 = 0
    var path = ""
}

struct ScanResult: Sendable {
    let root: FileNode
    let unreadable: Int
}

enum Scanner {
    private static let keys: Set<URLResourceKey> = [
        .nameKey, .isDirectoryKey, .isSymbolicLinkKey, .isVolumeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .linkCountKey, .fileResourceIdentifierKey,
        .mayShareFileContentKey, .fileContentIdentifierKey
    ]

    /// Liest den Baum ohne Rekursion ein, damit auch sehr tiefe Ordner den Stapel nicht sprengen.
    static func scan(_ rootURL: URL, progress: @Sendable (ScanProgress) -> Void) throws -> ScanResult {
        let manager = FileManager.default
        let root = FileNode(name: manager.displayName(atPath: rootURL.path), url: rootURL, isDirectory: true)
        var directories = [root]        // in Fundreihenfolge: Eltern stehen immer vor ihren Kindern
        var next = 0
        var hardLinks = Set<NSObject>()
        var clones = Set<Int64>()
        var unreadable = 0
        var status = ScanProgress()
        var lastReport = Date.distantPast

        while next < directories.count {
            try Task.checkCancellation()
            let directory = directories[next]
            next += 1

            autoreleasepool {
                let urls: [URL]
                do {
                    urls = try manager.contentsOfDirectory(at: directory.url, includingPropertiesForKeys: Array(keys))
                } catch {
                    unreadable += 1
                    return
                }
                for url in urls {
                    guard let values = try? url.resourceValues(forKeys: keys) else { unreadable += 1; continue }
                    let isDirectory = values.isDirectory == true && values.isSymbolicLink != true
                    let node = FileNode(name: values.name ?? url.lastPathComponent, url: url,
                                        isDirectory: isDirectory, parent: directory)
                    if isDirectory {
                        // Andere Laufwerke nicht mitzählen. /System/Volumes enthält dieselben Daten
                        // noch einmal (Firmlinks) und würde sonst doppelt gezählt.
                        if values.isVolume == true || url.path == "/System/Volumes" { continue }
                        directories.append(node)
                    } else {
                        var bytes = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
                        // Harte Verknüpfungen belegen den Platz nur einmal.
                        if (values.linkCount ?? 1) > 1, let id = values.fileResourceIdentifier as? NSObject,
                           !hardLinks.insert(id).inserted {
                            bytes = 0
                        }
                        // APFS-Klone teilen sich denselben Speicher und dürfen nur einmal zählen.
                        if values.mayShareFileContent == true, let id = values.fileContentIdentifier,
                           !clones.insert(id).inserted {
                            bytes = 0
                        }
                        node.size = bytes
                        status.files += 1
                        status.bytes += bytes
                    }
                    directory.children.append(node)
                }
            }

            if Date().timeIntervalSince(lastReport) > 0.15 {
                lastReport = Date()
                status.path = directory.url.path
                progress(status)
            }
        }

        // Rückwärts summieren: Unterordner sind fertig, bevor ihr Elternordner an der Reihe ist.
        for directory in directories.reversed() {
            directory.size = directory.children.reduce(0) { $0 + $1.size }
            directory.fileCount = directory.children.reduce(0) { $0 + $1.fileCount }
            directory.children.sort { $0.size > $1.size }
        }
        return ScanResult(root: root, unreadable: unreadable)
    }
}
