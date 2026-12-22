//
//  SettingShareSlider.swift
//  Zutto
//

import SwiftUI

/// A slider for a share of the whole, with its percentage beside it.
struct SettingShareSlider: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource?
    let range: ClosedRange<Double>
    @Binding var share: Double

    var body: some View {
        HStack {
            Slider(value: $share, in: range) {
                if let label {
                    Text(label)
                }
            }
            .labelsHidden()
            .frame(width: 180)

            Text(share, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit()
        }
    }
}

#Preview {
    SettingShareSlider(label: "Opacity:", range: 0.15...1, share: .constant(0.7))
        .padding()
}
