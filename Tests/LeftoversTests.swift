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
        check("Editor Daten", nil)
        check("com.firma.editor.pro.plist", nil, others: ["com.firma.editor.pro"])
        check("com.firma.editor.plist", .identifier, others: ["com.firma.editor.pro"])
        check("com.firma.editor", nil, others: ["com.firma.editor"])           // zweite Kopie installiert
        check("com.firma.editor", nil, id: "com.firma")                        // Kennung zu kurz
        check("com.apple.dt.Xcode", nil, id: "com.apple.dt.Xcode", name: "Xcode")
        check("Vim", nil, id: nil, name: "Vim")                                // Name zu kurz
        if failed > 0 { exit(1) }
        print("Alle Tests bestanden.")
    }
}
