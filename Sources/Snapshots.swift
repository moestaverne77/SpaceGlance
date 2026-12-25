import Foundation

/// Lokale Time-Machine-Schnappschüsse. Sie belegen Platz, erscheinen aber in keinem Ordner.
enum Snapshots {
    struct Item: Identifiable, Sendable, Equatable {
        /// Zeitstempel, wie ihn tmutil erwartet, z. B. 2026-12-25-101500.
        let id: String
        let date: Date
    }

    /// Schnappschüsse von macOS-Updates (com.apple.os.update…) verwaltet das System selbst, sie bleiben außen vor.
    static func parse(_ output: String) -> [Item] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let match = line.firstMatch(of: #/^com\.apple\.TimeMachine\.(\d{4}-\d{2}-\d{2}-\d{6})\.local\s*$/#),
                  let date = formatter.date(from: String(match.1)) else { return nil }
            return Item(id: String(match.1), date: date)
        }
    }

    /// nil, wenn macOS die Liste nicht herausgibt.
    static func list() -> [Item]? {
        run(["listlocalsnapshots", "/"]).map(parse)
    }

    /// Was macOS bei Bedarf selbst freigibt ("löschbar" im Finder). Schnappschüsse sind nur ein Teil davon;
    /// ihre einzelne Größe gibt macOS nicht über öffentliche Schnittstellen heraus.
    static func purgeable(at url: URL = FileManager.default.homeDirectoryForCurrentUser) -> Int64? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let free = values.volumeAvailableCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return nil }
        let size = available - Int64(free)
        return size > 0 ? size : nil
    }

    /// Löscht ohne Administratorrechte, was so geht, und gibt den Rest zurück.
    static func delete(_ items: [Item]) -> [Item] {
        for item in items { _ = run(["deletelocalsnapshots", item.id]) }
        return remaining(of: items)
    }

    static func remaining(of items: [Item]) -> [Item] {
        guard let now = list() else { return items }
        return items.filter(now.contains)
    }

    /// Für den Aufruf mit Administratorrechten. Die Zeitstempel bestehen nur aus Ziffern und Strichen.
    static func deleteScript(_ items: [Item]) -> String {
        let commands = items.map { "/usr/bin/tmutil deletelocalsnapshots \($0.id)" }.joined(separator: "; ")
        return "do shell script \"\(commands)\" with administrator privileges"
    }

    private static func run(_ arguments: [String]) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
