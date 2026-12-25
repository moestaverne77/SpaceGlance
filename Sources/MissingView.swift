import SwiftUI

/// Erklärt im Speicherbalken, warum ein Teil des belegten Platzes nicht eingelesen ist.
struct MissingView: View {
    let model: AppModel
    let volume: VolumeInfo
    let size: Int64
    @State private var others: [Missing.Volume]?

    private static let shownPaths = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nicht eingelesen: \(size.byteText)").font(.headline)

            if model.volumeUsed == nil, let root = model.root {
                Text("Eingelesen ist nur der Ordner „\(root.displayName)“. Der Rest des Volumes zählt hier mit.")
            }
            if let others {
                if !others.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Weitere Volumes auf derselben Platte:")
                        ForEach(others) { other in
                            HStack {
                                Text(other.name).lineLimit(1)
                                Spacer()
                                Text(other.used.byteText).monospacedDigit()
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                ProgressView().controlSize(.small)
            }
            if !model.locked.isEmpty { lockedItems }
            Text("Auch Schnappschüsse und Verwaltungsdaten von macOS belegen Platz, der in keinem Ordner erscheint.")
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 380, alignment: .leading)
        .task {
            let root = volume.root
            others = await Task.detached { Missing.otherVolumes(besides: root) }.value
        }
    }

    private var lockedItems: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nicht lesbare Objekte: \(model.locked.count.formatted())")
            ForEach(model.locked.prefix(Self.shownPaths), id: \.self) { path in
                Text(path).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(path)
            }
            if model.locked.count > Self.shownPaths {
                Text("und \((model.locked.count - Self.shownPaths).formatted()) weitere")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.fullDiskAccess {
                Text("Diese sperrt macOS auch mit Festplattenvollzugriff.").foregroundStyle(.secondary)
            } else {
                Text("Mit Festplattenvollzugriff kann SpaceGlance die meisten davon lesen.").foregroundStyle(.secondary)
                AccessButton()
            }
        }
    }
}
