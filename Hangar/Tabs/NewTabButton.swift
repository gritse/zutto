//
//  NewTabButton.swift
//  Hangar
//

import SwiftUI

/// The round "+" at the end of the tab strip: as tall as the strip and made of Liquid
/// Glass, like the one beside the system's window tab bar.
struct NewTabButton: View {
    /// How wide and tall the circle is.
    let diameter: CGFloat

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("New Tab", systemImage: "plus")
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help("New Tab")
    }
}

#Preview {
    NewTabButton(diameter: 28, action: {})
        .padding()
}
