//
//  SettingNumberField.swift
//  Zutto
//

import SwiftUI

/// A field for a number, with a stepper. What is typed counts once it is ended, with
/// Return or by leaving the field; the stepper's clicks are bound apart, as they come in
/// bursts.
struct SettingNumberField: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource?
    let range: ClosedRange<Double>
    let unit: LocalizedStringResource
    @Binding var number: Double
    @Binding var stepped: Double

    var body: some View {
        HStack {
            TextField(value: $number, format: .number.grouping(.never)) {
                name
            }
            .frame(width: 56)

            Stepper(value: $stepped, in: range) {
                name
            }

            Text(unit)
        }
        .labelsHidden()
    }

    @ViewBuilder private var name: some View {
        if let label {
            Text(label)
        }
    }
}

#Preview {
    SettingNumberField(label: "Size:", range: 1...300, unit: "pt", number: .constant(13), stepped: .constant(13))
        .padding()
}
