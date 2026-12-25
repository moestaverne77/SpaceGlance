import Foundation

/// Ein Eintrag im eingelesenen Verzeichnisbaum.
/// Der Baum wird im Hintergrund aufgebaut und danach nur noch auf dem Hauptthread geändert.
final class FileNode: Identifiable, @unchecked Sendable {
    let name: String
    let isDirectory: Bool
    /// Ordner, den der Finder als ein einziges Objekt zeigt (App, Fotomediathek, virtuelle Maschine …).
    let isPackage: Bool
    /// Endung, unter der der Platz bei den Dateiarten zählt. Alles in einem Paket zählt zum Paket.
    let kindKey: String
    var size: Int64
    var fileCount: Int
    var children: [FileNode] = []
    weak var parent: FileNode?

    /// Nur die Wurzel merkt sich ihre Adresse. Alle anderen Pfade werden bei Bedarf zusammengesetzt,
    /// sonst braucht ein ganzes Laufwerk mehrere Gigabyte Arbeitsspeicher.
    private let rootURL: URL?

    var url: URL {
        if let rootURL { return rootURL }
        guard let parent else { return URL(fileURLWithPath: name) }
        return parent.url.appendingPathComponent(name, isDirectory: isDirectory)
    }

    /// Name wie im Finder ("Programme" statt "Applications"). Nur für die Anzeige, nie für Pfade.
    var displayName: String { parent == nil ? name : FileManager.default.displayName(atPath: url.path) }

    var id: ObjectIdentifier { ObjectIdentifier(self) }

    init(name: String, isDirectory: Bool, isPackage: Bool = false, parent: FileNode? = nil, rootURL: URL? = nil) {
        self.isPackage = isPackage
        if let parent, parent.isPackage || parent.isInPackage {
            self.kindKey = parent.kindKey
        } else {
            self.kindKey = isDirectory && !isPackage ? "" : (name as NSString).pathExtension.lowercased()
        }
        self.name = name
        self.rootURL = rootURL
        self.isDirectory = isDirectory
        self.size = 0
        self.fileCount = isDirectory ? 0 : 1
        self.parent = parent
    }

    /// Liegt der Eintrag innerhalb eines Pakets?
    var isInPackage: Bool { ancestors.contains { $0.isPackage } }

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
    /// Pfade, die sich nicht lesen ließen.
    let locked: [String]
    let kinds: [String: KindTotal]
}

struct KindTotal: Sendable {
    var size: Int64 = 0
    var count = 0
}

enum Scanner {
    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isVolumeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .linkCountKey, .fileResourceIdentifierKey,
        .mayShareFileContentKey, .fileContentIdentifierKey
    ]

    /// Keine echten Ordner: Unter diesen Pfaden blendet macOS vorhandene Dateien noch einmal ein.
    private static let skippedPaths: Set<String> = ["/.nofollow", "/.resolve", "/.vol", "/dev", "/System/Volumes"]

    /// Liest den Baum ohne Rekursion ein, damit auch sehr tiefe Ordner den Stapel nicht sprengen.
    static func scan(_ rootURL: URL, progress: @Sendable (ScanProgress) -> Void) throws -> ScanResult {
        let manager = FileManager.default
        let rootIsPackage = (try? rootURL.resourceValues(forKeys: keys))?.isPackage == true
        let root = FileNode(name: manager.displayName(atPath: rootURL.path), isDirectory: true,
                            isPackage: rootIsPackage, rootURL: rootURL)
        var seenDirectories = Set<NSObject>()
        if let id = try? rootURL.resourceValues(forKeys: keys).fileResourceIdentifier as? NSObject {
            seenDirectories.insert(id)
        }
        var kinds: [String: KindTotal] = [:]
        var directories = [root]        // in Fundreihenfolge: Eltern stehen immer vor ihren Kindern
        var next = 0
        var hardLinks = Set<NSObject>()
        var clones = Set<Int64>()
        var locked: [String] = []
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
                    locked.append(directory.url.path)
                    return
                }
                let atDiskRoot = directory === root && rootURL.path == "/"
                for url in urls {
                    // Über den Namen prüfen: Der Pfadvergleich greift bei diesen Einträgen nicht zuverlässig.
                    if atDiskRoot && [".nofollow", ".resolve", ".vol"].contains(url.lastPathComponent) { continue }
                    guard let values = try? url.resourceValues(forKeys: keys) else { locked.append(url.path); continue }
                    let isDirectory = values.isDirectory == true && values.isSymbolicLink != true
                    let node = FileNode(name: url.lastPathComponent, isDirectory: isDirectory,
                                        isPackage: isDirectory && values.isPackage == true, parent: directory)
                    if isDirectory {
                        // Andere Laufwerke nicht mitzählen und keinen Ordner zweimal betreten,
                        // auch wenn er über einen zweiten Pfad erreichbar ist.
                        if values.isVolume == true || skippedPaths.contains(url.path) { continue }
                        if let id = values.fileResourceIdentifier as? NSObject,
                           !seenDirectories.insert(id).inserted { continue }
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
                        kinds[node.kindKey, default: KindTotal()].size += bytes
                        kinds[node.kindKey, default: KindTotal()].count += 1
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
        return ScanResult(root: root, locked: locked, kinds: kinds)
    }
}
