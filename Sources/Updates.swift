#if !APPSTORE
import SwiftUI

enum Pref {
    static let checkUpdates = "checkUpdates"
    static let announcedVersion = "announcedVersion"
    static let announcedAt = "announcedAt"
    static let skippedVersion = "skippedVersion"
}

struct UpdateInfo {
    let version: String
    let current: String
    let url: URL          // Zip-Datei des Releases oder, falls es keine gibt, die Release-Seite
    let notes: String
}

enum UpdateOutcome {
    case available(UpdateInfo)
    case upToDate(current: String)
    case failed(String)
}

/// Sucht auf GitHub nach einer neueren Version. Installiert wird erst nach Bestätigung, siehe `Installer`.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    nonisolated static let repo = "moestaverne77/SpaceGlance"

    @Published var pending: UpdateOutcome?     // wird als Hinweis angezeigt, sobald die App nichts anderes tut
    /// Die neue Version, solange sie weder installiert noch übersprungen ist. Dafür steht ein Knopf in der Seitenleiste.
    @Published private(set) var newer: UpdateInfo?
    @Published var checking = false
    private var nextCheck = Date.distantPast
    private var watcher: Task<Void, Never>?
    @Published var lastMessage: String?

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    var title: String {
        switch pending {
        case .available(let i): return String(localized: "Version \(i.version) ist verfügbar")
        case .upToDate: return String(localized: "SpaceGlance ist aktuell")
        case .failed: return String(localized: "Updatesuche nicht möglich")
        case nil: return ""
        }
    }

    var message: String {
        switch pending {
        case .upToDate(let c): return String(localized: "Du hast die neueste Version (\(c)).")
        case .failed(let m): return m
        default: return ""
        }
    }

    var available: UpdateInfo? { if case .available(let info) = pending { info } else { nil } }

    enum Stage: Equatable {
        case idle, installing
        case failed(String)
    }
    @Published var stage = Stage.idle

    func install(_ info: UpdateInfo) {
        let app = Bundle.main.bundleURL
        stage = .installing
        Task {
            do {
                try await Task.detached { try await Installer.install(zip: info.url, version: info.version, over: app) }.value
                Installer.relaunch(app)
                NSApp.terminate(nil)
            } catch {
                stage = .failed(error.localizedDescription)
            }
        }
    }

    /// Sucht beim Start und danach alle sechs Stunden, solange die App läuft. In den Einstellungen abschaltbar.
    func watch() {
        guard watcher == nil else { return }
        watcher = Task {
            while !Task.isCancelled {
                let isOn = UserDefaults.standard.object(forKey: Pref.checkUpdates) as? Bool ?? true
                if isOn, Date() >= nextCheck { await check(manual: false) }
                // Kurz genug, dass es auch nach dem Ruhezustand oder dem Einschalten bald weitergeht.
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    /// Das Fenster öffnet sich von selbst höchstens einmal am Tag. Dazwischen erinnert nur der Knopf.
    static func mayAnnounce(_ version: String, defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        let last = Date(timeIntervalSince1970: defaults.double(forKey: Pref.announcedAt))
        return defaults.string(forKey: Pref.announcedVersion) != version || now.timeIntervalSince(last) >= 24 * 3600
    }

    /// Zeigt das Update-Fenster zur bekannten neuen Version.
    func announce(_ info: UpdateInfo) {
        UserDefaults.standard.set(info.version, forKey: Pref.announcedVersion)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Pref.announcedAt)
        pending = .available(info)
    }

    func check(manual: Bool) async {
        if checking { return }
        checking = true
        defer { checking = false }

        let outcome = await Self.fetch(current: currentVersion)
        nextCheck = Date().addingTimeInterval(6 * 3600)
        switch outcome {
        case .available(let info):
            lastMessage = String(localized: "Neue Version \(info.version) verfügbar.")
            let skipped = UserDefaults.standard.string(forKey: Pref.skippedVersion) == info.version
            newer = skipped ? nil : info
            if manual || (!skipped && Self.mayAnnounce(info.version)) { announce(info) }
        case .upToDate(let c):
            lastMessage = String(localized: "Du hast die neueste Version (\(c)).")
            newer = nil
            if manual { pending = outcome }
        case .failed(let m):
            lastMessage = m
            // Oft fehlt nur kurz das Netz.
            nextCheck = Date().addingTimeInterval(30 * 60)
            if manual { pending = outcome }      // beim automatischen Suchen bleibt ein Fehler still
        }
    }

    func open(_ info: UpdateInfo) { NSWorkspace.shared.open(info.url) }
    func skip(_ info: UpdateInfo) {
        UserDefaults.standard.set(info.version, forKey: Pref.skippedVersion)
        newer = nil
    }

    // MARK: Abruf

    private struct Release: Decodable {
        struct Asset: Decodable { let name: String; let browser_download_url: String }
        let tag_name: String
        let html_url: String
        let body: String?
        let assets: [Asset]?
    }

    /// Nur https-Adressen von GitHub werden geöffnet.
    nonisolated private static func safe(_ s: String) -> URL? {
        guard let u = URL(string: s), u.scheme == "https", let h = u.host, h == "github.com" || h.hasSuffix(".github.com") else { return nil }
        return u
    }

    nonisolated private static func fetch(current: String) async -> UpdateOutcome {
        guard let api = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return .failed(String(localized: "Interner Fehler.")) }
        var req = URLRequest(url: api)
        req.timeoutInterval = 15
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("SpaceGlance/\(current)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return .failed(String(localized: "Keine gültige Antwort von GitHub.")) }
            if http.statusCode == 404 { return .failed(String(localized: "Es wurde noch keine veröffentlichte Version gefunden.")) }
            guard http.statusCode == 200 else { return .failed(String(localized: "GitHub antwortet mit Status \(String(http.statusCode)).")) }
            let rel = try JSONDecoder().decode(Release.self, from: data)
            let latest = rel.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            guard Installer.isNewer(latest, than: current) else { return .upToDate(current: current) }
            let zip = rel.assets?.first { $0.name.hasSuffix(".zip") && !$0.name.contains("unsigniert") }
                .flatMap { safe($0.browser_download_url) }
            guard let url = zip ?? safe(rel.html_url) else { return .failed(String(localized: "Die Download-Adresse ist ungültig.")) }
            return .available(UpdateInfo(version: latest, current: current, url: url, notes: rel.body ?? ""))
        } catch {
            return .failed(String(localized: "Keine Verbindung zu GitHub (\(error.localizedDescription))."))
        }
    }
}

/// Fenster mit den Neuerungen und der Installation.
struct UpdateView: View {
    @ObservedObject private var updates = UpdateChecker.shared
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let info = updates.available {
                Text("Version \(info.version) ist verfügbar").font(.title2.bold())
                Text("Du hast Version \(info.current).").foregroundStyle(.secondary)
                Text("Was ist neu").font(.headline)
                ScrollView {
                    Text(Installer.notes(info.notes, language: Bundle.main.preferredLocalizations.first ?? "en"))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))

                if case .failed(let reason) = updates.stage {
                    Label(reason, systemImage: "exclamationmark.triangle")
                }
                actions(info)
            } else {
                ContentUnavailableView("Kein Update verfügbar", systemImage: "checkmark.circle")
            }
        }
        .padding(20)
        .frame(width: 520, height: 420)
        // Auch beim Schließen über den roten Knopf zurücksetzen, damit die nächste Suche das Fenster wieder öffnet.
        .onDisappear {
            if updates.stage != .installing { updates.stage = .idle; updates.pending = nil }
        }
    }

    @ViewBuilder private func actions(_ info: UpdateInfo) -> some View {
        let possible = Installer.canInstall(over: Bundle.main.bundleURL) && info.url.pathExtension == "zip"
        HStack {
            if updates.stage == .installing {
                ProgressView().controlSize(.small)
                Text("Wird geladen und geprüft …")
                Spacer()
            } else {
                Button("Diese Version überspringen") { updates.skip(info); close() }
                Spacer()
                Button("Später", role: .cancel) { close() }
                    .keyboardShortcut(.cancelAction)
                if possible {
                    Button("Installieren und neu starten") { updates.install(info) }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Im Browser herunterladen") { updates.open(info); close() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        if case .failed = updates.stage {
            Button("Stattdessen im Browser herunterladen") { updates.open(info); close() }
                .buttonStyle(.link)
        }
    }

    private func close() {
        updates.stage = .idle
        updates.pending = nil
        dismissWindow(id: "update")
    }
}

/// Öffnet bei einer neuen Version das Update-Fenster, sonst zeigt es das Ergebnis der Suche.
private struct UpdateNotice: ViewModifier {
    @ObservedObject private var updates = UpdateChecker.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.controlActiveState) private var activeState

    func body(content: Content) -> some View {
        content
            .onChange(of: updates.available?.version) { _, version in
                if version != nil { openWindow(id: "update") }
            }
            .alert(updates.title,
                   isPresented: Binding(get: { activeState == .key && updates.pending != nil && updates.available == nil },
                                        set: { if !$0 && activeState == .key { updates.pending = nil } })) {
                Button("OK", role: .cancel) { updates.pending = nil }
            } message: {
                Text(updates.message)
            }
    }
}

/// Steht in der Seitenleiste, bis die neue Version installiert oder übersprungen ist.
struct UpdateButton: View {
    @ObservedObject private var updates = UpdateChecker.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let info = updates.newer {
            Button {
                updates.announce(info)
                openWindow(id: "update")
            } label: {
                Label("Update auf Version \(info.version) …", systemImage: "arrow.down.circle.fill").lineLimit(1)
            }
            .buttonStyle(.borderedProminent)
            .help("Zeigt, was neu ist, und installiert die neue Version")
            .padding(.top, 12)
        }
    }
}

extension View {
    func updateNotice() -> some View { modifier(UpdateNotice()) }
}
#else
import SwiftUI

extension View {
    /// Updates kommen hier über den App Store.
    func updateNotice() -> some View { self }
}
#endif
