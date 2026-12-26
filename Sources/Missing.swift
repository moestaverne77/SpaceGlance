import Foundation

/// Sammelt, was hinter "Nicht eingelesen" stecken kann.
enum Missing {
    struct Volume: Identifiable, Sendable, Equatable {
        let id: String      // Gerät, z. B. disk5s2
        let name: String
        let used: Int64
    }

    /// Ohne Festplattenvollzugriff verweigert macOS schon das Öffnen dieser Datei. Gelesen wird sie nicht.
    static var hasFullDiskAccess: Bool {
        let file = FileManager.default.userHome
            .appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db")
        let handle = open(file.path, O_RDONLY)
        if handle >= 0 { close(handle); return true }
        return errno != EPERM && errno != EACCES
    }

    /// Andere APFS-Volumes, die sich den Platz mit dem Volume unter `root` teilen, das größte zuerst.
    static func otherVolumes(besides root: URL) -> [Volume] {
        // diskutil gibt in der Sandbox keine Auskunft.
        if Distribution.isAppStore { return [] }
        var info = statfs()
        guard statfs(root.path, &info) == 0 else { return [] }
        let device = withUnsafeBytes(of: info.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }

        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["apfs", "list", "-plist"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parse(data, device: device)
    }

    /// `device` ist z. B. /dev/disk5s1 oder beim Startvolume der Schnappschuss /dev/disk3s1s1.
    static func parse(_ data: Data, device: String) -> [Volume] {
        guard let match = device.wholeMatch(of: #/\/dev\/(disk\d+s\d+)(?:s\d+)?/#),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let containers = list["Containers"] as? [[String: Any]] else { return [] }
        let own = String(match.1)
        for container in containers {
            let volumes = container["Volumes"] as? [[String: Any]] ?? []
            guard let current = volumes.first(where: { $0["DeviceIdentifier"] as? String == own }) else { continue }
            // System- und Datenvolume des Startvolumes werden zusammen eingelesen.
            func isStartup(_ volume: [String: Any]) -> Bool {
                !Set(volume["Roles"] as? [String] ?? []).isDisjoint(with: ["System", "Data"])
            }
            let startup = isStartup(current)
            return volumes.compactMap { volume in
                guard let id = volume["DeviceIdentifier"] as? String, id != own, !(startup && isStartup(volume)),
                      let used = (volume["CapacityInUse"] as? NSNumber)?.int64Value else { return nil }
                return Volume(id: id, name: volume["Name"] as? String ?? id, used: used)
            }.sorted { $0.used > $1.used }
        }
        return []
    }
}
