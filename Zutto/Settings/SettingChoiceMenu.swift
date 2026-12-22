//
//  SettingChoiceMenu.swift
//  Zutto
//

import SwiftUI

/// The menu of the values a setting takes.
struct SettingChoiceMenu: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource?
    let options: [SettingsOption]
    @Binding var value: String

    var body: some View {
        Picker(selection: $value) {
            ForEach(options) { option in
                Text(option.title)
                    .tag(option.value)
            }
        } label: {
            if let label {
                Text(label)
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}

#Preview {
    SettingChoiceMenu(label: "Offer:", options: [SettingsOption("stable", "Stable releases")], value: .constant("stable"))
        .padding()
}
