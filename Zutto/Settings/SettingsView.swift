//
//  SettingsView.swift
//  Zutto
//

import SwiftUI

/// The content of the settings window: a tab for each pane, in the window's toolbar as
/// macOS has it for settings.
struct SettingsView: View {
    @Bindable var store: WorkspacesStore

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView {
            ForEach(SettingsPane.all) { pane in
                Tab {
                    SettingsPaneView(store: store, pane: pane)
                } label: {
                    Label {
                        Text(pane.title)
                    } icon: {
                        Image(systemName: pane.symbol)
                    }
                }
            }
        }
        // The menu's commands go on working from here.
        .focusedSceneValue(\.workspacesStore, store)
        .modifier(ConfigFailureAlert(title: "There is a problem with the config", failure: $store.settingsFailure))
        .onWindowKeyChange { isKey in
            store.send(.settings(.windowKeyChanged(isKey: isKey)))
        }
        .onChange(of: store.settingsWindowRequest) { _, request in
            if request == .close {
                store.send(.settings(.windowRequestDone))
                dismiss()
            }
        }
        .onDisappear {
            // Without a well to change, the panel would stay over Zutto's own window.
            if NSColorPanel.sharedColorPanelExists {
                NSColorPanel.shared.close()
            }

            store.send(.settings(.windowClosed))
        }
    }
}

#Preview {
    SettingsView(store: .preview())
}
