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
        RoundGlassButton(title: "New Tab", systemImage: "plus", diameter: diameter, action: action)
    }
}

#Preview {
    NewTabButton(diameter: 28, action: {})
        .padding()
}
