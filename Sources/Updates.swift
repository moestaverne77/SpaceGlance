import SwiftUI

enum Pref {
    static let checkUpdates = "checkUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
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

/// Sucht auf GitHub nach einer neueren Version. Es wird nichts installiert: Bei einer neuen Version bietet die App den Download an.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    nonisolated static let repo = "moestaverne77/SpaceGlance"

    @Published var pending: UpdateOutcome?     // wird als Hinweis angezeigt, sobald die App nichts anderes tut
    @Published var checking = false
    @Published var lastMessage: String?

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    var title: String {
        switch pending {
        case .available(let i): return "Version \(i.version) ist verfügbar"
        case .upToDate: return "SpaceGlance ist aktuell"
        case .failed: return "Updatesuche nicht möglich"
        case nil: return ""
        }
    }

    var message: String {
        switch pending {
        case .available(let i):
            var t = "Du hast Version \(i.current). Möchtest du die neue Version herunterladen?"
            let notes = i.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty { t += "\n\n" + String(notes.prefix(300)) }
            return t
        case .upToDate(let c): return "Du hast die neueste Version (\(c))."
        case .failed(let m): return m
        case nil: return ""
        }
    }

    /// Beim Start: höchstens alle 12 Stunden und nur, wenn es in den Einstellungen nicht abgeschaltet ist.
    func autoCheckIfNeeded() async {
        guard UserDefaults.standard.object(forKey: Pref.checkUpdates) as? Bool ?? true else { return }
        let last = UserDefaults.standard.double(forKey: Pref.lastUpdateCheck)
        if last > 0, Date().timeIntervalSince1970 - last < 12 * 3600 { return }
        await check(manual: false)
    }

    func check(manual: Bool) async {
        if checking { return }
        checking = true
        defer { checking = false }
        if !manual { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Pref.lastUpdateCheck) }

        let outcome = await Self.fetch(current: currentVersion)
        switch outcome {
        case .available(let info):
            lastMessage = "Neue Version \(info.version) verfügbar."
            if manual || UserDefaults.standard.string(forKey: Pref.skippedVersion) != info.version { pending = outcome }
        case .upToDate(let c):
            lastMessage = "Du hast die neueste Version (\(c))."
            if manual { pending = outcome }
        case .failed(let m):
            lastMessage = m
            if manual { pending = outcome }      // beim automatischen Suchen bleibt ein Fehler still
        }
    }

    func open(_ info: UpdateInfo) { NSWorkspace.shared.open(info.url) }
    func skip(_ info: UpdateInfo) { UserDefaults.standard.set(info.version, forKey: Pref.skippedVersion) }

    // MARK: Abruf

    private struct Release: Decodable {
        struct Asset: Decodable { let name: String; let browser_download_url: String }
        let tag_name: String
        let html_url: String
        let body: String?
        let assets: [Asset]?
    }

    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ v: String) -> [Int] { v.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0 ..< max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Nur https-Adressen von GitHub werden geöffnet.
    nonisolated private static func safe(_ s: String) -> URL? {
        guard let u = URL(string: s), u.scheme == "https", let h = u.host, h == "github.com" || h.hasSuffix(".github.com") else { return nil }
        return u
    }

    nonisolated private static func fetch(current: String) async -> UpdateOutcome {
        guard let api = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return .failed("Interner Fehler.") }
        var req = URLRequest(url: api)
        req.timeoutInterval = 15
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("SpaceGlance/\(current)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return .failed("Keine gültige Antwort von GitHub.") }
            if http.statusCode == 404 { return .failed("Es wurde noch keine veröffentlichte Version gefunden.") }
            guard http.statusCode == 200 else { return .failed("GitHub antwortet mit Status \(http.statusCode).") }
            let rel = try JSONDecoder().decode(Release.self, from: data)
            let latest = rel.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            guard isNewer(latest, than: current) else { return .upToDate(current: current) }
            let zip = rel.assets?.first { $0.name.hasSuffix(".zip") && !$0.name.contains("unsigniert") }
                .flatMap { safe($0.browser_download_url) }
            guard let url = zip ?? safe(rel.html_url) else { return .failed("Die Download-Adresse ist ungültig.") }
            return .available(UpdateInfo(version: latest, current: current, url: url, notes: rel.body ?? ""))
        } catch {
            return .failed("Keine Verbindung zu GitHub (\(error.localizedDescription)).")
        }
    }
}

struct SettingsView: View {
    @AppStorage(Pref.checkUpdates) private var checkUpdates = true
    @ObservedObject private var updates = UpdateChecker.shared

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Beim Start nach Updates suchen", isOn: $checkUpdates)
                HStack {
                    Button("Jetzt nach Updates suchen") { Task { await updates.check(manual: true) } }
                        .disabled(updates.checking)
                    if updates.checking { ProgressView().controlSize(.small) }
                }
                Text(updates.lastMessage ?? "Installiert ist Version \(updates.currentVersion).")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Dafür fragt SpaceGlance die öffentliche Release-Seite auf GitHub ab. Dabei sieht GitHub deine IP-Adresse; von deinen Dateien wird nichts übertragen.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        // Das Ergebnis der manuellen Suche auch hier zeigen.
        .updateAlert()
    }
}

/// Hinweis auf eine neue Version oder das Ergebnis der Suche.
private struct UpdateAlert: ViewModifier {
    @ObservedObject private var updates = UpdateChecker.shared
    @Environment(\.controlActiveState) private var activeState
    let enabled: Bool

    func body(content: Content) -> some View {
        content.alert(updates.title,
                      isPresented: Binding(get: { enabled && activeState == .key && updates.pending != nil },
                                           set: { if !$0 && activeState == .key { updates.pending = nil } })) {
            if case .available(let info) = updates.pending {
                Button("Herunterladen") { updates.open(info); updates.pending = nil }
                Button("Diese Version überspringen") { updates.skip(info); updates.pending = nil }
                Button("Später", role: .cancel) { updates.pending = nil }
            } else {
                Button("OK", role: .cancel) { updates.pending = nil }
            }
        } message: {
            Text(updates.message)
        }
    }
}

extension View {
    /// `enabled` hält den Hinweis zurück, solange die App beschäftigt ist.
    func updateAlert(enabled: Bool = true) -> some View { modifier(UpdateAlert(enabled: enabled)) }
}
