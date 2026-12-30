import SwiftUI

/// Sprache der Oberfläche. Ohne eigene Wahl gilt die Systemsprache.
enum AppLanguage: String, CaseIterable {
    case system, de, en

    static var chosen: AppLanguage {
        let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
        let first = (domain?["AppleLanguages"] as? [String])?.first
        return first.flatMap { AppLanguage(rawValue: String($0.prefix(2))) } ?? .system
    }

    func save() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
    }
}

struct SettingsView: View {
    #if !APPSTORE
    @AppStorage(Pref.checkUpdates) private var checkUpdates = true
    @ObservedObject private var updates = UpdateChecker.shared
    #endif
    @State private var language = AppLanguage.chosen
    /// Die Sprache, mit der die App gestartet wurde.
    private static let launchLanguage = AppLanguage.chosen

    var body: some View {
        Form {
            Section("Sprache") {
                Picker("Sprache der App", selection: $language) {
                    Text("Wie das System").tag(AppLanguage.system)
                    // Sprachnamen bleiben in ihrer eigenen Sprache.
                    Text(verbatim: "Deutsch").tag(AppLanguage.de)
                    Text(verbatim: "English").tag(AppLanguage.en)
                }
                .onChange(of: language) { _, new in new.save() }
                if language != Self.launchLanguage {
                    HStack {
                        Text("Die neue Sprache gilt nach einem Neustart.")
                        #if !APPSTORE
                        Spacer()
                        Button("Jetzt neu starten") {
                            Installer.relaunch(Bundle.main.bundleURL)
                            NSApp.terminate(nil)
                        }
                        #endif
                    }
                }
            }
            #if !APPSTORE
            Section("Updates") {
                Toggle("Automatisch nach Updates suchen", isOn: $checkUpdates)
                HStack {
                    Button("Jetzt nach Updates suchen") { Task { await updates.check(manual: true) } }
                        .disabled(updates.checking)
                    if updates.checking { ProgressView().controlSize(.small) }
                }
                if let message = updates.lastMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Installiert ist Version \(updates.currentVersion).").font(.caption).foregroundStyle(.secondary)
                }
                Text("Dafür fragt SpaceGlance die öffentliche Release-Seite auf GitHub ab. Dabei sieht GitHub deine IP-Adresse; von deinen Dateien wird nichts übertragen.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            #endif
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .updateNotice()
    }
}
