//
//  SettingNumberField.swift
//  Zutto
//

import SwiftUI

/// A field for a number, with a stepper and the unit. The stepper's clicks are bound
/// apart, as they come in bursts.
struct SettingNumberField: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource
    let range: ClosedRange<Double>
    let unit: LocalizedStringResource
    @Binding var number: Double
    @Binding var stepped: Double

    var body: some View {
        HStack {
            NumberField(label: label, number: $number)

            Stepper(value: $stepped, in: range) {
                Text(label)
            }
            .labelsHidden()

            Text(unit)
        }
    }
}

#Preview {
    SettingNumberField(label: "Size:", range: 1...300, unit: "pt", number: .constant(13), stepped: .constant(13))
        .padding()
}
