import SwiftUI

/// Belegung eines Volumes, so gezählt wie in den Systemeinstellungen: Löschbarer Speicher gilt als verfügbar.
struct VolumeInfo: Sendable, Equatable {
    let root: URL
    let name: String
    let total: Int64
    let available: Int64
    var used: Int64 { total - available }

    /// Das Volume, auf dem `url` liegt.
    init?(containing url: URL) {
        let root = (try? url.resourceValues(forKeys: [.volumeURLKey]))?.volume ?? url
        // Das Startvolume ist schreibgeschützt. Die Angaben zum löschbaren Speicher hängen am Datenvolume.
        let source = root.path == "/" ? FileManager.default.homeDirectoryForCurrentUser : URL(fileURLWithPath: root.path)
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? source.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, total > 0,
              let free = values.volumeAvailableCapacity else { return nil }
        self.root = root
        self.name = FileManager.default.displayName(atPath: root.path)
        self.total = Int64(total)
        // Auf manchen externen Laufwerken meldet macOS hier 0.
        self.available = min(max(values.volumeAvailableCapacityForImportantUsage ?? 0, Int64(free)), Int64(total))
    }
}

/// Speicherbalken am unteren Rand der Seitenleiste. Die Farben sind dieselben wie bei den Dateiarten.
struct StorageBar: View {
    let model: AppModel
    let volume: VolumeInfo

    private struct Segment: Identifiable {
        let id: String
        let label: String
        let size: Int64
        let color: Color
        var kind: String?
    }

    @State private var showMissing = false
    private static let missing = "missing"

    private var segments: [Segment] {
        guard model.root != nil else {
            return [Segment(id: "used", label: String(localized: "Belegt"), size: volume.used, color: .gray)]
        }
        var result = model.mainKinds.map {
            Segment(id: "kind." + $0.id, label: $0.shortLabel, size: $0.size, color: $0.color, kind: $0.id)
        }
        let others = model.kinds.dropFirst(model.mainKinds.count).reduce(0) { $0 + $1.size }
        let missing = volume.used - model.kinds.reduce(0) { $0 + $1.size }
        result.append(Segment(id: "others", label: String(localized: "Andere Dateien"), size: others, color: .gray,
                              kind: AppModel.otherKinds))
        result.append(Segment(id: Self.missing, label: String(localized: "Nicht eingelesen"), size: missing,
                              color: .gray.opacity(0.5)))
        return result.filter { $0.size > 0 }
    }

    var body: some View {
        let segments = segments
        // Eingelesenes kann knapp über dem belegten Platz liegen, dann darf der Balken nicht überlaufen.
        let whole = max(volume.total, segments.reduce(0) { $0 + $1.size })
        VStack(alignment: .leading, spacing: 6) {
            Text(volume.name).font(.headline).lineLimit(1)
            Text("\(volume.used.byteText) von \(volume.total.byteText) verwendet")
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)

            GeometryReader { geometry in
                HStack(spacing: 0) {
                    ForEach(segments) { segment in
                        Rectangle().fill(segment.color)
                            .overlay(alignment: .trailing) { Rectangle().fill(.background).frame(width: 1) }
                            .frame(width: geometry.size.width * Double(segment.size) / Double(whole))
                            .contentShape(Rectangle())
                            .onTapGesture { highlight(segment) }
                            .help("\(segment.label): \(segment.size.byteText)")
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 14)
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                      alignment: .leading, spacing: 3) {
                ForEach(segments) { segment in
                    entry(segment.label, segment.size, segment.color)
                        .contentShape(Rectangle())
                        .onTapGesture { highlight(segment) }
                }
                entry(String(localized: "Verfügbar"), volume.available, .secondary.opacity(0.25))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .popover(isPresented: $showMissing, arrowEdge: .trailing) {
            MissingView(model: model, volume: volume, size: segments.first { $0.id == Self.missing }?.size ?? 0)
        }
    }

    private func entry(_ label: String, _ size: Int64, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).lineLimit(1)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("\(label): \(size.byteText)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(size.byteText)"))
    }

    /// Klick zeigt nur diese Dateiart, ein zweiter Klick wieder alles. "Nicht eingelesen" erklärt sich.
    private func highlight(_ segment: Segment) {
        if segment.id == Self.missing { showMissing = true }
        if let kind = segment.kind { model.toggleKind(kind) }
    }
}
