import Foundation

/// Wird aus LeftoversTests aufgerufen. Arbeitet in einem eigenen Wegwerf-Ordner.
func duplicatesTests() -> Int {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    defer { try? manager.removeItem(at: folder) }
    var failed = 0
    func expect(_ ok: Bool, line: Int = #line) { if !ok { failed += 1; print("Dubletten, Zeile \(line)") } }

    func write(_ path: String, middle: UInt8 = 7, size: Int = 300_000) -> URL {
        let url = folder.appendingPathComponent(path)
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data(repeating: 7, count: size)
        data[size / 2] = middle
        try? data.write(to: url)
        return url
    }
    let a = write("a.bin"), b = write("unter/umbenannt.txt")
    // Gleich groß, Anfang und Ende gleich, nur in der Mitte anders
    let other = write("anders.bin", middle: 8)
    let longer = write("länger.bin", size: 300_001)
    _ = write("Spiel.app/kopie.bin")
    _ = write(".versteckt/kopie.bin")
    let link = folder.appendingPathComponent("link.bin")
    try? manager.createSymbolicLink(at: link, withDestinationURL: a)

    let groups = (try? Duplicates.find([a, b, other, longer, link])) ?? []
    expect(groups.count == 1)
    expect(Set(groups.first?.files.map(\.url) ?? []) == [a, b])
    expect(groups.first?.waste == 300_000)

    if let result = try? Scanner.scan(folder, progress: { _ in }) {
        let found = Set(Duplicates.candidates(in: result.root, minimum: 1).map(\.lastPathComponent))
        expect(found == ["a.bin", "umbenannt.txt", "anders.bin", "länger.bin"])
    } else { expect(false) }

    // Nie alle Dateien einer Gruppe und nichts, dessen Gegenstück sich geändert hat.
    expect(Duplicates.removable([a, b], in: groups).isEmpty)
    expect(Duplicates.removable([b], in: groups) == [b])
    _ = write("a.bin", middle: 9)
    expect(Duplicates.removable([b], in: groups).isEmpty)
    return failed
}
