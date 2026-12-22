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
            // Also a request from before the view was there: it would stay, and the next
            // one would change nothing.
            .onChange(of: store.settingsWindowRequest, initial: true) { _, request in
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
