//
//  SettingsRowView.swift
//  Zutto
//

import SwiftUI

/// One row of a pane: the control its setting has, bound to the store.
struct SettingsRowView: View {
    @Bindable var store: WorkspacesStore
    let row: SettingsRow

    var body: some View {
        SettingRow(
            label: row.label,
            explanation: row.explanation,
            unreadable: store.settingsForm.unreadable(row.keys),
            isSet: store.settingsForm.isSet(row.keys),
            reset: { store.send(.settings(.changed(row.keys.map(ConfigEdit.reset)))) }
        ) {
            switch row.control {
            case .toggle(let title, let on, let off):
                Toggle(isOn: $store[setting: row.id, on: on, off: off]) {
                    Text(title)
                }

            case .choice(let options):
                SettingChoice(label: row.label, options: options, value: $store[settingChoice: row.id])

            case .number(let range, let unit):
                SettingNumberField(
                    label: row.label,
                    range: range,
                    unit: unit,
                    number: $store[settingNumber: row.id, in: range],
                    stepped: $store[steppedSetting: row.id, in: range]
                )

            case .windowSize:
                WindowSizeControl(
                    isGiven: $store.settingsGiveWindowSize,
                    columns: $store[settingNumber: "window-width", in: Double(WindowGrid.minimumColumns)...1000],
                    rows: $store[settingNumber: "window-height", in: Double(WindowGrid.minimumRows)...1000]
                )

            case .scrollSpeeds:
                ScrollSpeedFields(multiplier: $store.settingsScrollMultiplier)

            case .editConfigFile:
                Button {
                    store.perform(.openConfig)
                } label: {
                    Text(AppCommand.openConfig.title)
                }
            }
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
