import Foundation

/// Wird aus LeftoversTests aufgerufen. Arbeitet in einem eigenen Wegwerf-Ordner.
func cleanupTests() -> Int {
    let manager = FileManager.default
    let home = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? manager.removeItem(at: home) }
    func write(_ path: String) {
        let url = home.appendingPathComponent(path)
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(repeating: 1, count: 8192).write(to: url)
    }
    write("Downloads/setup.dmg")
    write("Downloads/brief.pdf")
    write("Library/Caches/com.firma.app/data")
    write("Library/Caches/com.apple.Safari/data")
    write("Documents/wichtig.dmg")
    try? manager.createSymbolicLink(at: home.appendingPathComponent("Library/Caches/link"),
                                    withDestinationURL: home.appendingPathComponent("Documents"))

    let found = Set(Cleanup.find(home: home, applications: home.appendingPathComponent("leer"), minimum: 1)
        .map(\.url.lastPathComponent))
    if found != ["setup.dmg", "com.firma.app"] {
        print("Aufräumen findet: \(found)")
        return 1
    }
    return 0
}
