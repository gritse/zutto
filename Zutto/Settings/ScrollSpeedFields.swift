//
//  ScrollSpeedFields.swift
//  Zutto
//

import SwiftUI

/// How far the trackpad and a notch of the mouse wheel scroll, which are one setting.
struct ScrollSpeedFields: View {
    @Binding var multiplier: ScrollMultiplier

    var body: some View {
        HStack {
            Text("Trackpad")
            NumberField(label: "Trackpad", number: $multiplier.precision)

            Text("Mouse wheel")
                .padding(.leading, 8)
            NumberField(label: "Mouse wheel", number: $multiplier.discrete)
        }
    }
}

#Preview {
    ScrollSpeedFields(multiplier: .constant(ScrollMultiplier()))
        .padding()
}
