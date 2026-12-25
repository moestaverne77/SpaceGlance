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

    let list = "Snapshots for disk /:\ncom.apple.TimeMachine.2026-12-25-101500.local\n"
        + "com.apple.os.update-ABC123\ncom.apple.TimeMachine.2026-12-25-101500; rm.local\n"
    let snapshots = Snapshots.parse(list)
    if snapshots.map(\.id) != ["2026-12-25-101500"] {
        print("Schnappschüsse: \(snapshots)")
        return 1
    }
    // Nur zur Ansicht im Protokoll: Was liefert und löscht tmutil hier wirklich?
    if ProcessInfo.processInfo.environment["CI"] != nil {
        let real = Snapshots.list()
        print("Löschbarer Speicher: \(Snapshots.purgeable().map(String.init) ?? "keine Auskunft")")
        print("Vorhandene Schnappschüsse: \(real?.map(\.id).description ?? "keine Auskunft")")
        print("Ohne Administratorrechte nicht löschbar: \(Snapshots.delete(real ?? []).map(\.id))")
    }
    return 0
}
