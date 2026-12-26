#if !APPSTORE
import SwiftUI

/// Freiwillige Spende. Es gibt nur Knöpfe, nie eine Nachfrage. Die App selbst sendet nichts, sie öffnet den Browser.
@MainActor enum Support {
    private static let payPalMe = "moestaverne"

    static func open() {
        if let url = URL(string: "https://paypal.me/\(payPalMe)") { NSWorkspace.shared.open(url) }
    }
}

struct SupportButton: View {
    private struct Style: ButtonStyle {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .brightness(configuration.isPressed ? -0.06 : 0)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }

    @State private var hover = false

    var body: some View {
        Button { Support.open() } label: {
            HStack(spacing: 6) {
                Text(verbatim: "☕️")
                Text("Kaffee spendieren").lineLimit(1)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background {
                Capsule().fill(Color(red: 1.0, green: 0.77, blue: 0.22))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(hover ? 0.5 : 0.3), lineWidth: 1))
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(Style())
        .onHover { hover = $0 }
        .help("SpaceGlance ist kostenlos. Spendiere gern einen Kaffee über PayPal.")
        .accessibilityLabel("Kaffee spendieren über PayPal")
    }
}

/// Karte im Hilfefenster.
struct SupportCard: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill").font(.title2).foregroundStyle(.pink).accessibilityHidden(true)
            Text("SpaceGlance ist kostenlos, der Quellcode ist einsehbar. Wenn es dir gefällt, spendiere gern einen Kaffee.")
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            SupportButton()
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
#endif
