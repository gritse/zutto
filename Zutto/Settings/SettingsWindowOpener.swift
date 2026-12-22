//
//  SettingsWindowOpener.swift
//  Zutto
//

import SwiftUI

/// Opens the settings window when the state asks for it. It is on Zutto's own window,
/// which is there as long as the app runs.
struct SettingsWindowOpener: ViewModifier {
    let store: WorkspacesStore

    @Environment(\.openSettings) private var openSettings

    func body(content: Content) -> some View {
        content
            .onChange(of: store.settingsWindowRequest) { _, request in
                if request == .open {
                    store.send(.settings(.windowRequestDone))
                    openSettings()
                }
            }
    }
}

#Preview {
    Text("Opens the settings when asked")
        .padding()
        .modifier(SettingsWindowOpener(store: .preview()))
}
