import Foundation
import Security

/// Sucht die Dateien, die eine App außerhalb ihres Pakets angelegt hat.
/// Lieber einen Rest übersehen als etwas Fremdes vorschlagen.
enum Leftovers {
    enum Match {
        case identifier     // trägt die eindeutige Kennung der App: vorausgewählt
        case name           // heißt nur wie die App: muss selbst angehakt werden
        case crashReport    // Absturzbericht der App: vorausgewählt
        case vendor         // vom selben Hersteller: muss selbst angehakt werden
    }

    struct Item: Identifiable, Sendable {
        let url: URL
        let size: Int64
        let match: Match
        var id: URL { url }
    }

    /// Ordner unterhalb von "Library". `byName` erlaubt dort auch Treffer über den App-Namen.
    private static let folders: [(path: String, byName: Bool)] = [
        ("Application Support", true), ("Caches", true), ("Logs", true),
        ("Preferences", false), ("Preferences/ByHost", false), ("Containers", false),
        ("Group Containers", false), ("Saved Application State", false), ("HTTPStorages", false),
        ("WebKit", false), ("Cookies", false), ("Application Scripts", false),
        ("LaunchAgents", false), ("LaunchDaemons", false), ("PrivilegedHelperTools", false),
        ("Application Support/CrashReporter", false), ("Logs/DiagnosticReports", false)
    ]

    /// Hier werden auch Einträge mit der Hersteller-Kennung gezeigt, etwa von einem Updater.
    private static let vendorFolders: Set<String> = ["LaunchAgents", "LaunchDaemons", "PrivilegedHelperTools",
                                                     "Preferences"]

    /// Geteilte Ordner beginnen oft nur mit der Entwickler-Kennung aus der Signatur.
    private static let teamFolders: Set<String> = ["Group Containers", "Application Scripts"]

    static func isTeamEntry(entry: String, teamID: String?) -> Bool {
        guard let teamID, teamID.count == 10 else { return false }
        return entry.lowercased().hasPrefix(teamID.lowercased() + ".")
    }

    private static func teamID(of app: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code, flags, &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// Absturzberichte heißen "Name_<Kennung>.plist" oder "Name-<Datum>.ips".
    static func isCrashReport(entry: String, appName: String) -> Bool {
        let entry = entry.lowercased(), name = appName.lowercased()
        if entry.hasPrefix(name + "_") { return entry.hasSuffix(".plist") }
        return entry.hasPrefix(name + "-") && entry.hasSuffix(".ips")
            && entry.dropFirst(name.count + 1).first?.isNumber == true
    }

    /// Dienste wie ein gemeinsamer Updater tragen nur die Kennung des Herstellers ("com.firma.").
    static func isVendorService(entry: String, bundleID: String?, otherIDs: Set<String>) -> Bool {
        guard let id = bundleID?.lowercased(), !id.hasPrefix("com.apple."), !otherIDs.contains(id) else { return false }
        let parts = id.split(separator: ".")
        guard parts.count >= 3 else { return false }
        let entry = entry.lowercased()
        // Dienste einer anderen installierten App gehören nicht dazu.
        return entry.hasPrefix("\(parts[0]).\(parts[1]).")
            && !otherIDs.contains { entry == $0 || entry.hasPrefix($0 + ".") }
    }

    /// - Parameter otherIDs: Kennungen aller anderen installierten Apps, in Kleinbuchstaben.
    static func match(entry: String, bundleID: String?, appName: String, otherIDs: Set<String>) -> Match? {
        let entry = entry.lowercased()
        let id = bundleID?.lowercased()
        // Kopien einer noch installierten App: nichts vorschlagen.
        if let id, otherIDs.contains(id) { return nil }

        // Zu kurze Kennungen wie "com.firma" würden alles desselben Herstellers treffen.
        if let id, id.split(separator: ".").count >= 3 {
            var rest = Substring(entry)
            if rest.hasPrefix("group.") {
                rest = rest.dropFirst(6)
            } else if let dot = rest.firstIndex(of: "."), rest.distance(from: rest.startIndex, to: dot) == 10 {
                rest = rest[rest.index(after: dot)...]      // Team-Kennung vor dem Namen
            }
            func belongs(to other: String) -> Bool { rest == other || rest.hasPrefix(other + ".") }
            if belongs(to: id) {
                // "com.firma.app.pro" gehört zur Pro-Version, wenn diese installiert ist.
                return otherIDs.contains { $0.count > id.count && belongs(to: $0) } ? nil : .identifier
            }
            // Manche Apps benutzen zusätzlich "com.firma.App-Name", etwa für ihre Einstellungen.
            let parts = id.split(separator: ".")
            let alternative = "\(parts[0]).\(parts[1]).\(appName.lowercased())"
            if ["", ".plist", ".savedstate"].contains(where: { entry == alternative + $0 }) { return .identifier }
        }
        return appName.count >= 4 && entry == appName.lowercased() ? .name : nil
    }

    static func find(for app: URL) -> [Item] {
        let manager = FileManager.default
        let bundleID = Bundle(url: app)?.bundleIdentifier
        // Teile von macOS lassen sich nicht löschen, ihre Daten bleiben unangetastet.
        // GarageBand, iMovie, Keynote usw. sind dagegen normale Apps.
        if app.resolvingSymlinksInPath().path.hasPrefix("/System/") || bundleID == "com.apple.Safari" { return [] }
        let appName = app.deletingPathExtension().lastPathComponent
        let (otherIDs, otherNames) = otherApps(except: app)
        let team = teamID(of: app)
        let libraries = [manager.homeDirectoryForCurrentUser.appendingPathComponent("Library"),
                         URL(fileURLWithPath: "/Library")]
        var items: [Item] = []
        for library in libraries {
            for folder in folders {
                let directory = library.appendingPathComponent(folder.path)
                for entry in (try? manager.contentsOfDirectory(atPath: directory.path)) ?? [] {
                    let uniqueName = !otherNames.contains(appName.lowercased())
                    var found = match(entry: entry, bundleID: bundleID, appName: appName, otherIDs: otherIDs)
                    if found == .name && !(folder.byName && uniqueName) { found = nil }
                    if found == nil && uniqueName && isCrashReport(entry: entry, appName: appName) { found = .crashReport }
                    if found == nil && vendorFolders.contains(folder.path)
                        && isVendorService(entry: entry, bundleID: bundleID, otherIDs: otherIDs) { found = .vendor }
                    if found == nil && teamFolders.contains(folder.path)
                        && isTeamEntry(entry: entry, teamID: team) { found = .vendor }
                    guard let found else { continue }
                    let url = directory.appendingPathComponent(entry)
                    items.append(Item(url: url, size: size(of: url), match: found))
                }
            }
        }
        return items.sorted { $0.size > $1.size }
    }

    private static func otherApps(except app: URL) -> (ids: Set<String>, names: Set<String>) {
        let manager = FileManager.default
        var folders = [URL(fileURLWithPath: "/Applications"),
                       manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        var ids = Set<String>(), names = Set<String>()
        var index = 0
        while index < folders.count {
            let top = index < 2
            let contents = (try? manager.contentsOfDirectory(at: folders[index], includingPropertiesForKeys: nil)) ?? []
            index += 1
            for url in contents {
                if url.pathExtension.lowercased() != "app" {
                    if top && url.hasDirectoryPath { folders.append(url) }     // eine Ebene Unterordner
                } else if url.standardizedFileURL.path != app.standardizedFileURL.path {
                    if let id = Bundle(url: url)?.bundleIdentifier { ids.insert(id.lowercased()) }
                    names.insert(url.deletingPathExtension().lastPathComponent.lowercased())
                }
            }
        }
        return (ids, names)
    }

    static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        func allocated(_ item: URL) -> Int64 {
            Int64((try? item.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0)
        }
        var total = allocated(url)
        if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) {
            for case let item as URL in enumerator { total += allocated(item) }
        }
        return total
    }
}
