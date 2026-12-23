//
//  SettingColorWell.swift
//  Zutto
//

import SwiftUI

/// A well for a colour, with where the colour comes from while the config does not change it.
struct SettingColorWell: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource?

    /// Where the colour comes from, or `nil` for the config's own.
    let origin: LocalizedStringResource?

    @Binding var color: CGColor

    var body: some View {
        HStack {
            ColorPicker(selection: $color, supportsOpacity: false) {
                if let label {
                    Text(label)
                }
            }
            .labelsHidden()
            .wellBaseline()

            if let origin {
                Text(origin)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    SettingColorWell(label: "Background:", origin: "From the theme", color: .constant(ConfigColor.color("#0000ff")))
        .padding()
}
