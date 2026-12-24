//
//  SettingsControlView.swift
//  Zutto
//

import SwiftUI

/// The control of a row, bound to the store.
struct SettingsControlView: View {
    @Bindable var store: WorkspacesStore
    let row: SettingsRow

    var body: some View {
        switch row.control {
        case .toggle(let title, let on, let off):
            Toggle(isOn: $store[setting: row.id, on: on, off: off]) {
                Text(title)
            }

        case .choice(let options):
            SettingChoiceMenu(label: row.label, options: options, value: $store[settingChoice: row.id])

        case .number(let range, let unit):
            SettingNumberField(
                label: row.label ?? "",
                range: range,
                unit: unit,
                number: $store[settingNumber: row.id, in: range],
                stepped: $store[steppedSetting: row.id, in: range]
            )

        case .share(let range):
            SettingShareSlider(label: row.label, range: range, share: $store[settingShare: row.id, in: range])

        case .color:
            SettingColorWell(label: row.label, origin: store.settingsForm.origin(of: row.id), color: $store[settingColor: row.id])

        case .theme:
            ThemeControl(names: store.settingsChoices.themes, theme: $store.settingsTheme, setting: $store.settingsThemeSetting)

        case .font:
            FontPicker(label: row.label ?? "", installed: store.settingsChoices.fonts, font: $store.settingsFont)

        case .palette:
            PaletteWells(
                isChanged: { store.settingsForm.isPaletteColorChanged($0) },
                color: { $store[settingPaletteColor: $0] },
                reset: { store.send(.settings(.changed([.setPaletteColor(index: $0, color: nil)]))) }
            )

        case .sound(let attention):
            SettingSoundPicker(
                label: row.label ?? "",
                isForAll: attention == nil,
                names: store.settingsChoices.sounds,
                sound: $store[settingSound: attention]
            )

        case .windowSize:
            WindowSizeControl(
                isGiven: $store.settingsGiveWindowSize,
                columns: $store[settingWindowSize: .columns],
                rows: $store[settingWindowSize: .rows]
            )

        case .scrollSpeeds:
            ScrollSpeedFields(multiplier: $store.settingsScrollMultiplier)

        case .programs:
            ProgramList(names: $store.settingsPrograms)

        case .editConfigFile:
            Button(AppCommand.openConfig.title) {
                store.perform(.openConfig)
            }
        }
    }
}

#Preview {
    SettingsControlView(store: .preview(), row: SettingsPane.general.groups[0].rows[0])
        .padding()
}
