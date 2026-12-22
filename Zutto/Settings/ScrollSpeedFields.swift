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

            TextField("Trackpad", value: $multiplier.precision, format: .number.grouping(.never))
                .frame(width: 48)

            Text("Mouse wheel")
                .padding(.leading, 8)

            TextField("Mouse wheel", value: $multiplier.discrete, format: .number.grouping(.never))
                .frame(width: 48)
        }
        .labelsHidden()
    }
}

#Preview {
    ScrollSpeedFields(multiplier: .constant(ScrollMultiplier()))
        .padding()
}
