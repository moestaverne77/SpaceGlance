import SwiftUI
import UniformTypeIdentifiers

/// Summe aller Dateien mit derselben Endung.
struct FileKind: Identifiable {
    let id: String          // Endung
    let label: String
    let size: Int64
    let count: Int
    let color: Color

    /// Ohne die Endung in Klammern, für enge Stellen.
    var shortLabel: String { label.components(separatedBy: " (.").first ?? label }
}

enum ViewMode: String { case tiles, columns }

@MainActor @Observable
final class AppModel: Identifiable {
    nonisolated let id = UUID()
    private(set) var root: FileNode?
    private(set) var zoomRoot: FileNode?
    var selection: FileNode?
    private(set) var expanded: Set<ObjectIdentifier> = []
    /// Pakete, deren Inhalt auf Wunsch angezeigt wird.
    private(set) var openedPackages: Set<ObjectIdentifier> = []
    /// Pakete, die nur in der Ordnerliste offen sind, weil eine Datei darin ausgewählt wurde.
    private(set) var listedPackages: Set<ObjectIdentifier> = []
    private(set) var kinds: [FileKind] = []
    private(set) var kindColors: [String: Color] = [:]
    /// Die Kachelansicht zeigt nur diese Dateiart.
    var highlightedKind: String? { didSet { if highlightedKind != oldValue { kindChosenAt = .now } } }
    @ObservationIgnored private var kindChosenAt = Date.distantPast
    /// Gilt je Fenster. Neue Fenster beginnen mit der zuletzt gewählten Ansicht.
    var viewMode = ViewMode(rawValue: UserDefaults.standard.string(forKey: "viewMode") ?? "") ?? .tiles {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: "viewMode") }
    }
    private(set) var progress: ScanProgress?
    /// Pfade, die sich beim Einlesen nicht lesen ließen.
    private(set) var locked: [String] = []
    private(set) var fullDiskAccess = AppModel.hasFullDiskAccess
    /// In der Sandbox lässt sich das nur prüfen, wenn der Benutzerordner freigegeben ist. Sonst kein falscher Rat.
    private static var hasFullDiskAccess: Bool {
        !Access.shared.covers(FileManager.default.userHome) || Missing.hasFullDiskAccess
    }
    /// Laut macOS belegter Platz, wenn ein ganzes Laufwerk eingelesen wird.
    private(set) var volumeUsed: Int64?
    /// Das zuletzt eingelesene Volume, vorher das Startvolume.
    private(set) var volume = VolumeInfo(containing: URL(fileURLWithPath: "/"))
    /// Wird bei jeder Änderung am Baum erhöht, damit die Kachelansicht neu rechnet.
    private(set) var revision = 0
    var previewURL: URL?
    var trashCandidate: FileNode?
    var appToRemove: FileNode?
    var errorMessage: String?
    var photoToDelete: PhotoLibrary.Photo?
    var photoDeleted = false
    /// So viele über SpaceGlance gelöschte Fotos liegen vermutlich noch in "Zuletzt gelöscht".
    private(set) var recentlyDeletedPhotos = PhotoLibrary.recentDeletions.count
    var showFolderPicker = false
    private var kindTotals: [String: KindTotal] = [:]
    private var scanTask: Task<Void, Never>?
    /// Name des Ordners, der gerade einzeln neu eingelesen wird.
    private(set) var refreshing: String?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// Zählt mit, was aus dem Baum entfernt wurde, damit ein laufendes Einlesen es nicht zurückbringt.
    @ObservationIgnored private var removals = 0

    var isScanning: Bool { progress != nil }
    var canZoomIn: Bool { selection.map { showsContents($0) && $0 !== zoomRoot } ?? false }
    var canZoomOut: Bool { zoomRoot != nil && zoomRoot !== root }
    var canTrash: Bool { selection.map(mayTrash) ?? false }

    /// Im Inneren eines Pakets wird nie gelöscht: Das würde die App oder Mediathek beschädigen.
    func mayTrash(_ node: FileNode) -> Bool { node !== root && !node.isInPackage }

    /// Ordner, deren Inhalt sichtbar ist. Pakete nur, wenn sie ausdrücklich geöffnet wurden.
    func showsContents(_ node: FileNode) -> Bool {
        node.isDirectory && (!node.isPackage || openedPackages.contains(node.id))
    }

    /// Auch Pakete, in denen schon eine Datei ausgewählt wurde.
    func listsContents(_ node: FileNode) -> Bool { showsContents(node) || listedPackages.contains(node.id) }

    /// Klappt einen Ordner in der Liste auf oder zu.
    func setExpanded(_ node: FileNode, _ open: Bool) {
        if open {
            expanded.insert(node.id)
        } else {
            expanded.remove(node.id)
            // Eine Auswahl im zugeklappten Ordner wäre nicht mehr zu sehen.
            if let selection, selection !== node, selection.isInside(node) { self.selection = node }
        }
    }

    func togglePackage(_ node: FileNode) {
        listedPackages.remove(node.id)
        if openedPackages.remove(node.id) != nil {
            expanded.remove(node.id)
            if let selection, selection !== node, selection.isInside(node) { self.selection = node }
            if let zoomRoot, zoomRoot.isInside(node) { self.zoomRoot = node.parent ?? root }
        } else {
            openedPackages.insert(node.id)
            expanded.insert(node.id)
        }
        revision += 1
    }

    // MARK: Einlesen

    func scan(_ url: URL) {
        Access.shared.grant(url)
        scanTask?.cancel()
        progress = ScanProgress(path: url.path)
        volume = VolumeInfo(containing: url)
        volumeUsed = (try? url.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true ? volume?.used : nil
        clear()

        scanTask = Task {
            let (updates, continuation) = AsyncStream.makeStream(of: ScanProgress.self,
                                                                 bufferingPolicy: .bufferingNewest(1))
            let worker = Task.detached(priority: .userInitiated) {
                defer { continuation.finish() }
                return try Scanner.scan(url) { continuation.yield($0) }
            }
            await withTaskCancellationHandler {
                for await update in updates where !Task.isCancelled { progress = update }
                if let result = try? await worker.value, !Task.isCancelled {
                    root = result.root
                    zoomRoot = result.root
                    locked = result.locked
                    fullDiskAccess = Self.hasFullDiskAccess
                    expanded = [result.root.id]
                    // Wer ein Paket selbst einliest, will hineinschauen.
                    if result.root.isPackage { openedPackages = [result.root.id] }
                    kindTotals = result.kinds
                    updateKinds()
                }
            } onCancel: {
                worker.cancel()
            }
            if !Task.isCancelled { progress = nil }
        }
    }

    /// Nach dem Löschen und beim Zurückkehren in die App.
    func refreshVolume() async {
        guard let root = volume?.root else { return }
        let fresh = await Task.detached { VolumeInfo(containing: root) }.value
        // In der Zwischenzeit kann ein anderes Volume gewählt worden sein.
        guard let fresh, fresh.root == volume?.root else { return }
        volume = fresh
        if volumeUsed != nil { volumeUsed = fresh.used }
    }

    private func clear() {
        cancelRefresh()
        root = nil; zoomRoot = nil; selection = nil; expanded = []; openedPackages = []; listedPackages = []
        kinds = []; kindTotals = [:]; highlightedKind = nil; previewURL = nil
    }

    /// Das Fenster wird geschlossen.
    func close() {
        cancelScan()
        clear()
    }

    func cancelScan() { scanTask?.cancel(); progress = nil }

    func rescan() { if let url = root?.url { scan(url) } }

    var canRefresh: Bool { root != nil && refreshing == nil }

    /// Liest nur einen Ordner samt Unterordnern neu ein. Ohne Auswahl den, der gerade vergrößert ist.
    func refresh(_ node: FileNode?) {
        guard canRefresh, let root, let target = (node ?? zoomRoot)?.refreshTarget else { return }
        let manager = FileManager.default, url = target.url
        // Etwa bei einem abgezogenen Laufwerk. Den Baum dann nicht leeren.
        guard manager.fileExists(atPath: root.url.path) else {
            errorMessage = String(localized: "„\(root.displayName)“ ist nicht mehr vorhanden.")
            return
        }
        if target === root { return rescan() }

        refreshing = target.displayName
        refreshTask = Task {
            while !Task.isCancelled, self.node(at: url) === target {
                guard manager.fileExists(atPath: url.path) else {
                    OpenWindows.shared.forget([url])
                    break
                }
                let before = removals
                let uncounted = target.uncountedPaths
                let worker = Task.detached(priority: .userInitiated) {
                    try Scanner.scan(url, uncounted: uncounted) { _ in }
                }
                let result = await withTaskCancellationHandler { try? await worker.value } onCancel: { worker.cancel() }
                // Eine offene Rückfrage bezieht sich noch auf den alten Eintrag.
                while !Task.isCancelled, trashCandidate != nil || appToRemove != nil {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                guard !Task.isCancelled, let result else { break }
                // Inzwischen wurde etwas gelöscht oder der Ordner selbst verschwand: noch einmal.
                if removals != before || !manager.fileExists(atPath: url.path) { continue }
                replaceContents(of: target, with: result)
                break
            }
            if !Task.isCancelled {
                refreshing = nil
                await refreshVolume()
            }
        }
    }

    func cancelRefresh() {
        refreshTask?.cancel()
        refreshing = nil
    }

    /// Auswahl, Vergrößerung und offene Ordner bleiben erhalten, soweit es sie noch gibt.
    private func replaceContents(of folder: FileNode, with result: ScanResult) {
        let selected = selection.flatMap { folder.names(to: $0) }
        let zoomed = zoomRoot.flatMap { folder.names(to: $0) }
        var open: [ObjectIdentifier] = [], opened: [ObjectIdentifier] = [], listed: [ObjectIdentifier] = []
        var pairs = [(folder, result.root)]
        while let (old, new) = pairs.popLast() {
            for child in old.children where child.isDirectory {
                let isOpen = expanded.contains(child.id), isOpened = openedPackages.contains(child.id)
                let isListed = listedPackages.contains(child.id)
                guard isOpen || isOpened || isListed,
                      let match = new.children.first(where: { $0.isDirectory && $0.name == child.name }) else { continue }
                if isOpen { open.append(match.id) }
                if isOpened { opened.append(match.id) }
                if isListed { listed.append(match.id) }
                pairs.append((child, match))
            }
        }

        discard(folder.children)
        for (kind, total) in result.kinds {
            kindTotals[kind, default: KindTotal()].size += total.size
            kindTotals[kind, default: KindTotal()].count += total.count
        }
        folder.adoptContents(of: result.root)
        expanded.formUnion(open)
        openedPackages.formUnion(opened)
        listedPackages.formUnion(listed)
        if let zoomed {
            let node = folder.deepest(along: zoomed)
            zoomRoot = node.isDirectory ? node : node.parent
        }
        if let selected { selection = folder.deepest(along: selected) }

        let path = folder.url.path
        locked.removeAll { $0 == path || $0.hasPrefix(path + "/") }
        locked += result.locked
        updateKinds()
    }

    /// Zieht Einträge, die aus dem Baum fallen, von den Dateiarten ab und vergisst ihren Zustand.
    /// Sonst könnte ein neuer Eintrag an derselben Speicheradresse ihn erben.
    private func discard(_ nodes: [FileNode]) {
        var removed = nodes
        while let item = removed.popLast() {
            if item.isDirectory {
                expanded.remove(item.id)
                openedPackages.remove(item.id)
                listedPackages.remove(item.id)
                removed.append(contentsOf: item.children)
            } else {
                kindTotals[item.kindKey]?.size -= item.size
                kindTotals[item.kindKey]?.count -= 1
            }
        }
    }

    // MARK: Navigation

    func select(_ node: FileNode?) {
        selection = node
        guard let node else { return }
        let ancestors = node.ancestors
        expanded.formUnion(ancestors.map(\.id))
        listedPackages.formUnion(ancestors.filter(\.isPackage).map(\.id))
        if let zoomRoot, !node.isInside(zoomRoot) { self.zoomRoot = root }
    }

    func zoomIn() { if canZoomIn { zoomRoot = selection } }
    func zoomOut() { if canZoomOut { zoomRoot = zoomRoot?.parent ?? root } }
    func zoom(to node: FileNode) { zoomRoot = node }

    // MARK: Aktionen

    func open(_ node: FileNode) {
        if !NSWorkspace.shared.open(node.url) { errorMessage = String(localized: "„\(node.name)“ konnte nicht geöffnet werden.") }
    }

    func reveal(_ node: FileNode) { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }

    #if !APPSTORE
    func showInPhotos(_ photo: PhotoLibrary.Photo) {
        Task { if let message = await PhotoLibrary.show(photo) { errorMessage = message } }
    }
    #endif

    /// Die Kachel bleibt stehen: Der Platz wird erst frei, wenn "Zuletzt gelöscht" geleert ist.
    func deleteInPhotos(_ photo: PhotoLibrary.Photo) {
        Task {
            do {
                guard try await PhotoLibrary.delete(photo) else { return }
                PhotoLibrary.recentDeletions.append(.now)
                refreshDeletedPhotos()
                photoDeleted = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Nach 30 Tagen löscht Fotos selbst, dann fällt auch der Hinweis weg.
    func refreshDeletedPhotos() { recentlyDeletedPhotos = PhotoLibrary.recentDeletions.count }

    func dismissDeletedPhotos() {
        PhotoLibrary.recentDeletions = []
        refreshDeletedPhotos()
    }

    /// Öffnet oder schließt die Vorschau der Auswahl.
    func togglePreview() -> Bool {
        guard let selection else { return false }
        previewURL = previewURL == nil ? selection.url : nil
        return true
    }

    func copyPath(_ node: FileNode) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(node.url.path, forType: .string)
    }

    /// Apps bekommen ein eigenes Fenster mit ihren zugehörigen Dateien, alles andere die Rückfrage.
    func requestTrash(_ node: FileNode?) {
        guard let node, mayTrash(node) else { return }
        if node.isPackage && node.url.pathExtension.lowercased() == "app" {
            appToRemove = node
        } else {
            trashCandidate = node
        }
    }

    func moveToTrash(_ node: FileNode) {
        guard mayTrash(node), isInTree(node) else { return }
        OpenWindows.shared.forget(trash([node.url]))
    }

    func remove(app: FileNode?, leftovers: [URL]) {
        if let app, !mayTrash(app) || !isInTree(app) { return }
        let appURL = app?.url
        OpenWindows.shared.forget(trash((appURL.map { [$0] } ?? []) + leftovers, required: appURL))
    }

    #if !APPSTORE
    /// Endgültig. Der Aufrufer fragt vorher nach.
    func emptyTrash() {
        var failure: NSDictionary?
        NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&failure)
        if let failure, failure[NSAppleScript.errorNumber] as? Int != -128 {
            errorMessage = failure[NSAppleScript.errorMessage] as? String ?? String(localized: "Der Papierkorb konnte nicht geleert werden.")
        }
    }

    /// Endgültig. Der Aufrufer fragt vorher nach. Nach dem Passwort fragt bei Bedarf macOS selbst.
    func deleteSnapshots(_ items: [Snapshots.Item]) async {
        let protected = await Task.detached { Snapshots.delete(items) }.value
        guard !protected.isEmpty else { return }
        var failure: NSDictionary?
        NSAppleScript(source: Snapshots.deleteScript(protected))?.executeAndReturnError(&failure)
        if failure?[NSAppleScript.errorNumber] as? Int == -128 { return }   // im Passwortfenster abgebrochen
        if await !Task.detached(operation: { Snapshots.remaining(of: protected) }).value.isEmpty {
            errorMessage = String(localized: "Nicht alle Schnappschüsse konnten gelöscht werden.")
        }
    }
    #endif

    /// Legt alles in den Papierkorb und gibt zurück, was tatsächlich weg ist.
    /// Was Administratorrechte braucht, geht gesammelt an den Finder, damit nur einmal bestätigt werden muss.
    /// Scheitert `required` (die App), bleibt der Rest erhalten.
    private func trash(_ urls: [URL], required: URL? = nil) -> [URL] {
        var done: [URL] = []
        var needsAdmin: [URL] = []
        for (index, url) in urls.enumerated() {
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                done.append(url)
            } catch let error as CocoaError where error.code == .fileWriteNoPermission {
                // Verknüpfungen nie an den Finder geben: Er könnte das Ziel statt der Verknüpfung löschen.
                let isLink = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                if isLink {
                    errorMessage = error.localizedDescription
                } else if url == required {
                    // Die App selbst braucht den Finder: alles zusammen übergeben. Wird abgebrochen, bleibt alles.
                    let rest = urls[index...].filter {
                        (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink != true
                    }
                    let removed = trashWithFinder(Array(rest))
                    return removed.contains(url) ? done + removed : done
                } else {
                    needsAdmin.append(url)
                }
            } catch {
                errorMessage = error.localizedDescription
                if url == required { return done }
            }
        }
        return needsAdmin.isEmpty ? done : done + trashWithFinder(needsAdmin)
    }

    /// Der Eintrag im eingelesenen Baum, falls er dazugehört.
    private func node(at url: URL) -> FileNode? {
        guard let root else { return nil }
        let base = root.url.pathComponents, target = url.pathComponents
        guard target.starts(with: base) else { return nil }
        var node = root
        for name in target.dropFirst(base.count) {
            guard let child = node.children.first(where: { $0.name == name }) else { return nil }
            node = child
        }
        return node
    }

    /// Ein Eintrag, der nicht mehr zum Baum gehört, kennt seinen Pfad nicht mehr und darf nie gelöscht werden.
    private func isInTree(_ node: FileNode) -> Bool { self.node(at: node.url) === node }

    /// Nimmt Gelöschtes aus dem Baum, auch wenn es in einem anderen Fenster gelöscht wurde.
    func forget(_ urls: [URL]) {
        for url in urls {
            guard let root else { return }
            if root.url.pathComponents.starts(with: url.pathComponents) {
                clear()         // Der eingelesene Ordner selbst ist weg.
            } else if let node = node(at: url) {
                removeFromTree(node)
            }
        }
    }

    private func removeFromTree(_ node: FileNode) {
        removals += 1
        discard([node])
        for ancestor in node.ancestors {
            ancestor.size -= node.size
            ancestor.fileCount -= node.fileCount
        }
        for ancestor in node.ancestors { ancestor.children.sort { $0.size > $1.size } }
        if let zoomRoot, zoomRoot.isInside(node) { self.zoomRoot = node.parent }
        if let selection, selection.isInside(node) {
            // In der Spaltenansicht bleibt der Ordner offen, sonst fielen alle Spalten zu.
            self.selection = viewMode == .columns ? node.parent : nil
        }
        node.parent?.children.removeAll { $0 === node }
        updateKinds()
    }

    #if APPSTORE
    /// Aus der Sandbox heraus darf SpaceGlance den Finder nicht um Hilfe bitten.
    private func trashWithFinder(_ urls: [URL]) -> [URL] {
        errorMessage = String(localized: "Dafür fehlt SpaceGlance die Berechtigung. Lege das Objekt im Finder selbst in den Papierkorb.")
        return []
    }
    #else
    /// Für Objekte, die dem Administrator gehören: Der Finder fragt selbst nach dem Passwort.
    /// SpaceGlance sieht das Passwort nie.
    private func trashWithFinder(_ urls: [URL]) -> [URL] {
        let files = urls.map { url -> String in
            let path = url.path
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            return "(POSIX file \"\(path)\" as alias)"
        }
        let source = "tell application \"Finder\" to delete {\(files.joined(separator: ", "))}"
        var failure: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&failure)

        // Nur das aus der Liste nehmen, was wirklich weg ist.
        let removed = urls.filter { !FileManager.default.fileExists(atPath: $0.path) }
        if removed.count == urls.count { return removed }

        switch failure?[NSAppleScript.errorNumber] as? Int {
        case -128:      // im Passwortfenster abgebrochen
            break
        case -1743:     // Steuerung des Finders nicht erlaubt
            errorMessage = String(localized: "Erlaube SpaceGlance unter Systemeinstellungen › Datenschutz & Sicherheit › Automation, den Finder zu steuern.")
        default:
            errorMessage = failure?[NSAppleScript.errorMessage] as? String
                ?? String(localized: "Der Finder konnte nicht alles in den Papierkorb legen.")
        }
        return removed
    }
    #endif

    // MARK: Dateiarten

    /// Diese Arten stehen einzeln im Speicherbalken, alle übrigen gemeinsam unter "Andere Dateien".
    var mainKinds: ArraySlice<FileKind> { kinds.prefix(5) }
    /// Steht in `highlightedKind` für "Andere Dateien". Eine Dateiendung kann keinen Schrägstrich enthalten.
    static let otherKinds = "/andere"

    /// Welche Dateiarten die Kachelansicht zeigt, nil für alle.
    var kindFilter: ((String) -> Bool)? {
        guard let highlightedKind else { return nil }
        guard highlightedKind == Self.otherKinds else { return { $0 == highlightedKind } }
        let main = Set(mainKinds.map(\.id))
        return { !main.contains($0) }
    }

    var filterLabel: String? {
        if highlightedKind == Self.otherKinds { return String(localized: "Andere Dateien") }
        return kinds.first { $0.id == highlightedKind }?.label
    }

    /// Wählt eine Dateiart oder hebt die Wahl wieder auf.
    func toggleKind(_ id: String) { highlightedKind = highlightedKind == id ? nil : id }

    /// Klick in der Liste. Hat die Liste die Zeile mit demselben Klick schon ausgewählt, bleibt es dabei.
    func clickKind(_ id: String) {
        if highlightedKind == id, Date.now.timeIntervalSince(kindChosenAt) < 0.4 { return }
        toggleKind(id)
    }

    private static let palette: [Color] = [.blue, .orange, .green, .pink, .purple, .yellow, .teal, .red, .indigo, .mint, .brown, .cyan]

    private func updateKinds() {
        let sorted = kindTotals.filter { $0.value.count > 0 }.sorted { $0.value.size > $1.value.size }
        kinds = sorted.enumerated().map { index, entry in
            FileKind(id: entry.key, label: Self.label(for: entry.key), size: entry.value.size, count: entry.value.count,
                     color: index < Self.palette.count ? Self.palette[index] : .gray)
        }
        // Wurde die letzte Datei der gewählten Art gelöscht, wieder alles zeigen.
        if let highlightedKind, highlightedKind != Self.otherKinds, kindTotals[highlightedKind]?.count ?? 0 <= 0 { self.highlightedKind = nil }
        kindColors = Dictionary(uniqueKeysWithValues: kinds.map { ($0.id, $0.color) })
        revision += 1
    }

    private static func label(for ext: String) -> String {
        if ext.isEmpty { return String(localized: "Ohne Endung") }
        let names = ["photoslibrary": String(localized: "Fotomediathek"),
                     "vmwarevm": String(localized: "Virtuelle Maschine (VMware)"),
                     "bundle": String(localized: "Programmpaket")]
        if let name = names[ext] { return "\(name) (.\(ext))" }
        if let type = UTType(filenameExtension: ext), !type.isDynamic, let text = type.localizedDescription {
            return "\(text) (.\(ext))"
        }
        return ".\(ext)"
    }
}

extension Int64 {
    var byteText: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}
