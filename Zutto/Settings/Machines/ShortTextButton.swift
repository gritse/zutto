//
//  ShortTextButton.swift
//  Zutto
//

import SwiftUI

/// A few orange words that something is wrong, which a click spells out in a popover.
struct ShortTextButton<Details: View>: View {
    let text: String

    /// What the popover shows. It is handed what closes it.
    @ViewBuilder let details: (@escaping () -> Void) -> Details

    @State private var isShowingDetails = false

    @Environment(\.colorScheme) private var colorScheme

    /// The system's orange is too pale for small letters on a light ground: this has a
    /// contrast of 4.7 on the grey of a group.
    private static var darkOrange: Color { Color(red: 0.62, green: 0.37, blue: 0) }

    var body: some View {
        Button(text) {
            isShowingDetails = true
        }
        .buttonStyle(.plain)
        .foregroundStyle(colorScheme == .dark ? Color.orange : Self.darkOrange)
        .popover(isPresented: $isShowingDetails, arrowEdge: .bottom) {
            details { isShowingDetails = false }
                // Not the row's small grey letters, which reach in here.
                .font(.body)
                .foregroundStyle(.primary)
                .frame(width: 340, alignment: .leading)
                .padding()
        }
    }
}

#Preview {
    ShortTextButton(text: "Couldn’t connect") { _ in
        Text("Why it could not.")
    }
    .padding()
}
