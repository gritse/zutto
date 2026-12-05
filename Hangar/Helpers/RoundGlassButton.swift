//
//  RoundGlassButton.swift
//  Hangar
//

import SwiftUI

/// A round button made of Liquid Glass with a symbol in it, like the "+" beside the
/// system's window tab bar. It reacts when the pointer presses it.
struct RoundGlassButton: View {
    /// What the button does, in words: its accessible label and its help tag.
    let title: LocalizedStringKey

    /// The SF Symbol in the circle.
    let systemImage: String

    /// How wide and tall the circle is.
    let diameter: CGFloat

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(title)
    }
}

#Preview {
    RoundGlassButton(title: "New Tab", systemImage: "plus", diameter: 28, action: {})
        .padding()
}
