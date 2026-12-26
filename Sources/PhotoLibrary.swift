import AppKit
import AVFoundation
import Photos

/// Zeigt und löscht einzelne Fotos über die Fotos-App. Die Dateien in der Mediathek fasst SpaceGlance nie selbst an.
enum PhotoLibrary {
    /// Ein Original in einer Fotomediathek.
    struct Photo: Sendable {
        let library: URL
        let uuid: String
        let name: String
        /// Kennung, unter der Fotos das Bild führt.
        var identifier: String { uuid + "/L0/001" }
    }

    enum Failure: LocalizedError {
        case notAllowed, notFound, otherLibrary

        var errorDescription: String? {
            switch self {
            case .notAllowed:
                String(localized: "Erlaube SpaceGlance unter Systemeinstellungen › Datenschutz & Sicherheit › Fotos den Zugriff.")
            case .notFound:
                String(localized: "In der System-Fotomediathek gibt es dieses Foto nicht, oder es ist schon gelöscht.")
            case .otherLibrary where Distribution.isAppStore:
                String(localized: "Es ließ sich nicht bestätigen, dass die Datei zur System-Fotomediathek gehört. Es wurde nichts gelöscht.")
            case .otherLibrary:
                String(localized: "Es ließ sich nicht bestätigen, dass die Datei zur System-Fotomediathek gehört. Es wurde nichts gelöscht. Benutze stattdessen „In Fotos zeigen“.")
            }
        }
    }

    /// `path` ist der Weg ab der Mediathek. Nur Originale tragen verlässlich die Kennung ihres Fotos im Namen,
    /// z. B. originals/A/A1B2C3D4-….heic, bei Live Photos zusätzlich …_3.mov.
    static func uuid(path: [String]) -> String? {
        guard path.first == "originals", path.count > 1, let file = path.last else { return nil }
        let stem = (file as NSString).deletingPathExtension
        let pattern = #/([0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12})(?:_\w+)?/#
        return stem.wholeMatch(of: pattern).map { String($0.1) }
    }

    static func photo(for node: FileNode) -> Photo? {
        guard !node.isDirectory, node.kindKey == "photoslibrary" else { return nil }
        var path = [node.name]
        var current = node.parent
        while let folder = current, !(folder.isPackage && folder.name.lowercased().hasSuffix(".photoslibrary")) {
            path.insert(folder.name, at: 0)
            current = folder.parent
        }
        guard let library = current, let uuid = uuid(path: path) else { return nil }
        return Photo(library: library.url, uuid: uuid, name: node.name)
    }

    // MARK: Zuletzt gelöscht

    /// So lange behält Fotos gelöschte Bilder höchstens.
    private static let keptFor: TimeInterval = 30 * 24 * 3600

    static func stillKept(_ deletions: [Date], now: Date = .now) -> [Date] {
        deletions.filter { now.timeIntervalSince($0) < keptFor }
    }

    /// Zeitpunkte der Löschungen über SpaceGlance. Ob das Album inzwischen geleert wurde, verrät macOS nicht.
    static var recentDeletions: [Date] {
        get { stillKept(UserDefaults.standard.array(forKey: "photoDeletions") as? [Date] ?? []) }
        set { UserDefaults.standard.set(newValue, forKey: "photoDeletions") }
    }

    @MainActor static func openApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    #if !APPSTORE
    // MARK: Zeigen

    /// Fehlertext oder nil. Fotos sucht in der Mediathek, die dort gerade geöffnet ist.
    @MainActor static func show(_ photo: Photo) async -> String? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") else { return nil }
        // Erst starten lassen, sonst wartet das Skript auf den Programmstart und SpaceGlance steht so lange still.
        _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        // Die Kennung besteht nur aus Ziffern, Buchstaben und Strichen.
        let source = "with timeout of 20 seconds\n"
            + "tell application id \"com.apple.Photos\" to spotlight media item id \"\(photo.identifier)\"\n"
            + "end timeout"
        var failure: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&failure)
        guard let failure else { return nil }
        if failure[NSAppleScript.errorNumber] as? Int == -1743 {
            return String(localized: "Erlaube SpaceGlance unter Systemeinstellungen › Datenschutz & Sicherheit › Automation, Fotos zu steuern.")
        }
        return String(localized: "Fotos konnte das Bild nicht zeigen. Prüfe, ob dort die Mediathek „\(photo.library.lastPathComponent)“ geöffnet ist.")
    }
    #endif

    // MARK: Löschen

    /// Verschiebt das Foto nach "Zuletzt gelöscht". Liefert false, wenn die Rückfrage von macOS abgelehnt wurde.
    static func delete(_ photo: Photo) async throws -> Bool {
        guard await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized else { throw Failure.notAllowed }
        let identifier = photo.identifier
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            throw Failure.notFound
        }
        // Eine kopierte Mediathek enthält dieselben Kennungen. Ohne diese Prüfung
        // träfe das Löschen das Foto in der System-Mediathek statt das angeklickte.
        var isSame = false
        if let file = await originalFile(of: asset) { isSame = contains(photo.library, file) }
        if !isSame, let system = systemLibrary() { isSame = plain(system) == plain(photo.library) }
        guard isSame else { throw Failure.otherLibrary }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil))
            }
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        }
    }

    private static func originalFile(of asset: PHAsset) async -> URL? {
        await withCheckedContinuation { continuation in
            let options = PHContentEditingInputRequestOptions()
            options.isNetworkAccessAllowed = false
            // So liefert Fotos das Original und nicht die bearbeitete Fassung.
            options.canHandleAdjustmentData = { _ in true }
            asset.requestContentEditingInput(with: options) { input, _ in
                continuation.resume(returning: input?.fullSizeImageURL ?? (input?.audiovisualAsset as? AVURLAsset)?.url)
            }
        }
    }

    /// Einstellung des Fotos-Dienstes. Nicht dokumentiert, daher nur die zweite Quelle.
    static func systemLibrary() -> URL? {
        // Der Container eines anderen Programms ist in der Sandbox tabu.
        if Distribution.isAppStore { return nil }
        let file = FileManager.default.userHome.appendingPathComponent(
            "Library/Containers/com.apple.photolibraryd/Data/Library/Preferences/com.apple.photolibraryd.plist")
        return (NSDictionary(contentsOf: file)?["SystemLibraryPath"] as? String).map { URL(fileURLWithPath: $0) }
    }

    /// Einheitliche Schreibweise: Dasselbe Volume ist auch unter /System/Volumes/Data erreichbar.
    static func plain(_ url: URL) -> [String] {
        let parts = url.resolvingSymlinksInPath().pathComponents
        let data = ["/", "System", "Volumes", "Data"]
        return parts.starts(with: data) ? ["/"] + parts.dropFirst(data.count) : parts
    }

    static func contains(_ library: URL, _ file: URL) -> Bool {
        let base = plain(library), target = plain(file)
        return target.count > base.count && target.starts(with: base)
    }
}
