import Foundation

@main
struct LeftoversTests {
    static func main() {
        var failed = 0
        func check(_ entry: String, _ expected: Leftovers.Match?, id: String? = "com.firma.editor",
                   name: String = "Editor", others: Set<String> = [], line: Int = #line) {
            let got = Leftovers.match(entry: entry, bundleID: id, appName: name, otherIDs: others)
            if got != expected { failed += 1; print("Zeile \(line): \(entry) -> \(String(describing: got))") }
        }
        check("com.firma.editor", .identifier)
        check("com.firma.Editor.plist", .identifier)
        check("com.firma.editor.savedState", .identifier)
        check("group.com.firma.editor", .identifier)
        check("AB12CD34EF.com.firma.editor", .identifier)
        check("Editor", .name)
        check("com.firma.editorpro.plist", nil)
        check("com.firma.other", nil)
        check("com.insta360.Insta360 Studio.plist", .identifier, id: "com.insta360.studio", name: "Insta360 Studio")
        check("com.insta360.Insta360 Link.plist", nil, id: "com.insta360.studio", name: "Insta360 Studio")
        check("Editor Daten", nil)
        check("com.firma.editor.pro.plist", nil, others: ["com.firma.editor.pro"])
        check("com.firma.editor.plist", .identifier, others: ["com.firma.editor.pro"])
        check("com.firma.editor", nil, others: ["com.firma.editor"])           // zweite Kopie installiert
        check("com.firma.editor", nil, id: "com.firma")                        // Kennung zu kurz
        check("com.apple.garageband10", .identifier, id: "com.apple.garageband10", name: "GarageBand")
        check("GarageBand", .name, id: "com.apple.garageband10", name: "GarageBand")
        check("com.apple.iMovieApp", nil, id: "com.apple.garageband10", name: "GarageBand")
        check("Vim", nil, id: nil, name: "Vim")                                // Name zu kurz
        func expect(_ ok: Bool, line: Int = #line) { if !ok { failed += 1; print("Zeile \(line) fehlgeschlagen") } }
        func crash(_ entry: String) -> Bool { Leftovers.isCrashReport(entry: entry, appName: "Editor") }
        expect(crash("Editor_86F39C9F-EAC9.plist"))
        expect(crash("Editor-2026-12-24-101500.ips"))
        expect(!crash("Editor-Pro-2026-12-24.ips"))
        expect(!crash("EditorPro_86F39C9F.plist"))
        func vendor(_ entry: String, others: Set<String> = []) -> Bool {
            Leftovers.isVendorService(entry: entry, bundleID: "com.firma.editor", otherIDs: others)
        }
        expect(vendor("com.firma.Updater.wake.plist"))
        expect(!vendor("com.firmament.updater.plist"))
        expect(!Leftovers.isVendorService(entry: "com.apple.other.plist", bundleID: "com.apple.garageband10", otherIDs: []))
        expect(!vendor("com.firma.other.helper", others: ["com.firma.other"]))

        expect(vendor("com.firma.updater.config.plist"))
        expect(Leftovers.isTeamEntry(entry: "AB12CD34EF.EditorShared", teamID: "AB12CD34EF"))
        expect(!Leftovers.isTeamEntry(entry: "ZZ12CD34EF.EditorShared", teamID: "AB12CD34EF"))
        expect(!Leftovers.isTeamEntry(entry: "AB12CD34EF.EditorShared", teamID: nil))

        failed += cleanupTests()
        failed += treemapTests()
        failed += duplicatesTests()

        expect(Installer.isNewer("1.10.0", than: "1.9.3"))
        expect(!Installer.isNewer("v1.1", than: "1.1.0"))
        let body = "### Deutsch\r\n- Neu\r\n\r\n### English\r\n- New"
        expect(Installer.notes(body, language: "de") == "- Neu")
        expect(Installer.notes(body, language: "en") == "- New")
        expect(Installer.notes("nur Text", language: "de") == "nur Text")
        // Eine fremde App darf die Prüfung nie bestehen, auch eine von Apple signierte nicht.
        do {
            try Installer.verifySignature(of: URL(fileURLWithPath: "/System/Applications/Calculator.app"),
                                          identifier: "com.apple.calculator", team: "64L64HAPWZ")
            expect(false)
        } catch {}

        if failed > 0 { exit(1) }
        print("Alle Tests bestanden.")
    }
}
