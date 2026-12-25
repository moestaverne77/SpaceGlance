import SwiftUI

/// Zeigt Fehler des Modells im gerade aktiven Fenster. In einem anderen läge die Meldung dahinter.
private struct ErrorAlert: ViewModifier {
    @Bindable var model: AppModel
    @Environment(\.controlActiveState) private var activeState

    func body(content: Content) -> some View {
        content.alert("Das hat nicht geklappt",
                      isPresented: Binding(get: { activeState == .key && model.errorMessage != nil },
                                           set: { if !$0 && activeState == .key { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

extension View {
    func errorAlert(_ model: AppModel) -> some View { modifier(ErrorAlert(model: model)) }
}
