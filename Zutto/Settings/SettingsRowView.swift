//
//  SettingsRowView.swift
//  Zutto
//

import SwiftUI

/// One row of a pane: its setting's control, with what is beside and under it.
struct SettingsRowView: View {
    let store: WorkspacesStore
    let row: SettingsRow

    var body: some View {
        LabeledSetting(
            label: row.label,
            explanation: row.explanation,
            warning: store.settingsForm.warning(row.keys, themes: store.settingsChoices.themes),
            isSet: store.settingsForm.isSet(row.keys),
            reset: { store.send(.settings(.changed(row.keys.map(ConfigEdit.reset)))) }
        ) {
            SettingControlView(store: store, row: row)
        }
    }
}

#Preview {
    Form {
        ForEach(SettingsPane.window.groups) { group in
            ForEach(group.rows) { row in
                SettingsRowView(store: .preview(), row: row)
            }
        }
    }
    .formStyle(.columns)
    .padding()
}
