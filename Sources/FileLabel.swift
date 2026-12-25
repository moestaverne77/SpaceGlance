import SwiftUI

/// Name und Symbol einer Datei wie im Finder, der Ort steht klein darunter. Der genaue Pfad erscheint als Hilfetext.
struct FileLabel: View {
    let url: URL
    var note: String?

    var body: some View {
        HStack {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(FileManager.default.displayName(atPath: url.path)).lineLimit(1).truncationMode(.middle)
                Text(url.deletingLastPathComponent().locationText)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .help(url.path)
    }
}

extension URL {
    /// Ort in den Namen des Finders, z. B. "Library › Caches". Im Benutzerordner ohne den Weg dorthin.
    var locationText: String {
        let manager = FileManager.default
        guard let parts = manager.componentsToDisplay(forPath: path) else { return path }
        let home = manager.homeDirectoryForCurrentUser
        if pathComponents.starts(with: home.pathComponents), pathComponents.count > home.pathComponents.count,
           let start = manager.componentsToDisplay(forPath: home.path), parts.starts(with: start) {
            return parts.dropFirst(start.count).joined(separator: " › ")
        }
        return parts.joined(separator: " › ")
    }
}

extension FileNode {
    /// Weg vom eingelesenen Ordner bis hierher.
    var locationText: String {
        (ancestors.reversed() + [self]).map(\.displayName).joined(separator: " › ")
    }
}
