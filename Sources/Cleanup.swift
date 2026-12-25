import Foundation

/// Sucht typische Platzfresser an bekannten Orten. Vorgeschlagen werden immer einzelne
/// Einträge, nie der Sammelordner selbst.
enum Cleanup {
    enum Category: CaseIterable, Sendable {
        case installers, xcode, caches, logs, backups

        var title: String {
            switch self {
            case .installers: String(localized: "Installationsdateien")
            case .xcode: String(localized: "Xcode-Zwischendaten")
            case .caches: String(localized: "Caches")
            case .logs: String(localized: "Protokolle")
            case .backups: String(localized: "iPhone- und iPad-Backups")
            }
        }

        var hint: String {
            switch self {
            case .installers: String(localized: "Meist nach der Installation nicht mehr nötig.")
            case .xcode: String(localized: "Xcode erzeugt diese Daten bei Bedarf neu.")
            case .caches: String(localized: "Apps legen sie neu an. Beende die betreffende App vorher.")
            case .logs: String(localized: "Nur zur Fehlersuche nötig.")
            case .backups: String(localized: "Vorsicht: Ein gelöschtes Backup lässt sich nicht neu erzeugen.")
            }
        }
    }

    struct Item: Identifiable, Sendable {
        let url: URL
        let size: Int64
        let category: Category
        var id: URL { url }
    }

    /// Kleinere Einträge machen die Liste nur unübersichtlich.
    static let minimumSize: Int64 = 10_000_000

    static func isInstaller(_ name: String) -> Bool {
        ["dmg", "pkg", "iso", "xip"].contains((name as NSString).pathExtension.lowercased())
    }

    static func find(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                     applications: URL = URL(fileURLWithPath: "/Applications"),
                     minimum: Int64 = minimumSize) -> [Item] {
        var items: [Item] = []

        func add(_ url: URL, _ category: Category) {
            if Task.isCancelled { return }
            // Verknüpfungen nie anfassen: Sie können irgendwohin zeigen.
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { return }
            let size = Leftovers.size(of: url)
            if size >= minimum { items.append(Item(url: url, size: size, category: category)) }
        }

        func children(_ url: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        }

        for folder in ["Downloads", "Desktop"] {
            for url in children(home.appendingPathComponent(folder)) where isInstaller(url.lastPathComponent) {
                add(url, .installers)
            }
        }
        for url in children(applications) where url.pathExtension == "app" {
            if Bundle(url: url)?.bundleIdentifier?.hasPrefix("com.apple.InstallAssistant") == true {
                add(url, .installers)
            }
        }

        let library = home.appendingPathComponent("Library")
        for folder in ["Developer/Xcode/DerivedData", "Developer/Xcode/iOS DeviceSupport",
                       "Developer/CoreSimulator/Caches"] {
            for url in children(library.appendingPathComponent(folder)) { add(url, .xcode) }
        }
        for url in children(library.appendingPathComponent("Caches"))
        where !url.lastPathComponent.hasPrefix("com.apple.") {
            add(url, .caches)
        }
        for url in children(library.appendingPathComponent("Logs")) { add(url, .logs) }
        for url in children(library.appendingPathComponent("Application Support/MobileSync/Backup")) {
            add(url, .backups)
        }
        return items.sorted { $0.size > $1.size }
    }

    static func trashSize(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Int64 {
        let trash = home.appendingPathComponent(".Trash")
        let contents = (try? FileManager.default.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)) ?? []
        return contents.reduce(0) { $0 + Leftovers.size(of: $1) }
    }
}
