import AppKit
import Observation

/// Zwei Ausgaben aus demselben Code: die von GitHub mit vollem Umfang und die für den App Store in der Sandbox.
/// Gebaut wird die zweite mit APPSTORE=1 ./build.sh, siehe docs/APPSTORE.md.
enum Distribution {
    #if APPSTORE
    static let isAppStore = true
    #else
    static let isAppStore = false
    #endif
}

extension FileManager {
    /// Der echte Benutzerordner. In der Sandbox zeigt `homeDirectoryForCurrentUser` nur auf den Container der App.
    var userHome: URL {
        guard let entry = getpwuid(getuid()), let path = entry.pointee.pw_dir else { return homeDirectoryForCurrentUser }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }
}

/// Ordner, die in der Sandbox freigegeben sind. Ohne Sandbox gilt alles als freigegeben.
@MainActor @Observable
final class Access {
    static let shared = Access()
    private static let key = "grantedFolders"
    private var folders: [URL] = []

    private init() {
        guard Distribution.isAppStore else { return }
        for data in UserDefaults.standard.array(forKey: Self.key) as? [Data] ?? [] {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
                                     bookmarkDataIsStale: &stale),
                  url.startAccessingSecurityScopedResource() else { continue }
            folders.append(url)
        }
    }

    func covers(_ url: URL) -> Bool {
        !Distribution.isAppStore || folders.contains { url.pathComponents.starts(with: $0.pathComponents) }
    }

    /// Merkt sich einen Ordner, den der Benutzer ausgewählt oder ins Fenster gezogen hat, auch für den nächsten Start.
    func grant(_ url: URL) {
        guard !covers(url) else { return }
        // Liefert false, wenn der Zugriff wie beim Hineinziehen schon besteht. Das ist kein Fehler.
        _ = url.startAccessingSecurityScopedResource()
        folders.append(url)
        guard let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                               relativeTo: nil) else { return }
        let saved = UserDefaults.standard.array(forKey: Self.key) as? [Data] ?? []
        UserDefaults.standard.set(saved + [data], forKey: Self.key)
    }

    /// Lässt den Benutzer `url` freigeben und liefert den Ordner, den er gewählt hat.
    func request(_ url: URL) -> URL? {
        if covers(url) { return url }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.showsHiddenFiles = false
        panel.directoryURL = url
        panel.prompt = String(localized: "Freigeben")
        panel.message = String(localized: "Klicke auf „Freigeben“, damit SpaceGlance „\(FileManager.default.displayName(atPath: url.path))“ lesen darf.")
        guard panel.runModal() == .OK, let chosen = panel.url else { return nil }
        grant(chosen)
        return covers(url) ? url : chosen
    }
}
