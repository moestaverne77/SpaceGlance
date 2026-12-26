#if !APPSTORE
import Foundation
import Security

/// Lädt eine neue Version, prüft sie und ersetzt die laufende App.
enum Installer {
    enum Failure: LocalizedError {
        case download, unpack, signature, version, replace(String)

        var errorDescription: String? {
            switch self {
            case .download: String(localized: "Der Download ist fehlgeschlagen.")
            case .unpack: String(localized: "Die heruntergeladene Datei ließ sich nicht entpacken.")
            case .signature: String(localized: "Die neue Version ist nicht gültig signiert. Sie wurde nicht installiert.")
            case .version: String(localized: "Die heruntergeladene Datei enthält nicht die erwartete Version.")
            case .replace(let reason): String(localized: "Die App ließ sich nicht ersetzen: \(reason)")
            }
        }
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            v.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) ?? 0 }
        }
        let x = parts(a), y = parts(b)
        for i in 0 ..< max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Der Abschnitt "### Deutsch" bzw. "### English" der Release-Beschreibung, sonst alles.
    static func notes(_ body: String, language: String) -> String {
        let heading = language.hasPrefix("de") ? "### Deutsch" : "### English"
        let lines = body.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        guard let start = lines.firstIndex(of: heading) else {
            return body.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return lines[(start + 1)...].prefix { !$0.hasPrefix("### ") }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Selbst installieren geht nur, wenn die laufende App signiert ist und ersetzt werden darf.
    static func canInstall(over app: URL) -> Bool {
        Leftovers.teamID(of: app) != nil
            && !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    /// Nur eine mit Developer ID desselben Teams signierte App mit derselben Kennung besteht.
    static func verifySignature(of app: URL, identifier: String, team: String) throws {
        let text = "anchor apple generic and identifier \"\(identifier)\""
            + " and certificate 1[field.1.2.840.113635.100.6.2.6] exists"
            + " and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
            + " and certificate leaf[subject.OU] = \"\(team)\""
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement
        else { throw Failure.signature }
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else { throw Failure.signature }
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static func install(zip source: URL, version: String, over app: URL) async throws {
        let manager = FileManager.default
        guard let team = Leftovers.teamID(of: app), let identifier = Bundle(url: app)?.bundleIdentifier else {
            throw Failure.signature
        }
        let (file, response) = try await URLSession.shared.download(from: source)
        defer { try? manager.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.download }

        let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: app, create: true)
        defer { try? manager.removeItem(at: folder) }
        guard run("/usr/bin/ditto", ["-x", "-k", file.path, folder.path]) else { throw Failure.unpack }

        let new = folder.appendingPathComponent("SpaceGlance.app")
        try verifySignature(of: new, identifier: identifier, team: team)
        // Gatekeeper prüft zusätzlich die Notarisierung durch Apple.
        guard run("/usr/sbin/spctl", ["--assess", "--type", "execute", new.path]) else { throw Failure.signature }

        let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
        let current = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        // Nie eine ältere Version einspielen.
        guard info?["CFBundleShortVersionString"] as? String == version,
              isNewer(version, than: current?["CFBundleShortVersionString"] as? String ?? "0")
        else { throw Failure.version }

        do {
            _ = try manager.replaceItemAt(app, withItemAt: new)
        } catch {
            throw Failure.replace(error.localizedDescription)
        }
    }

    /// Startet die App neu, sobald dieser Prozess beendet ist.
    static func relaunch(_ app: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Pid und Pfad als Argumente übergeben, nie in den Befehlstext einsetzen.
        process.arguments = ["-c", "while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$1\"",
                             String(ProcessInfo.processInfo.processIdentifier), app.path]
        try? process.run()
    }
}
#endif
