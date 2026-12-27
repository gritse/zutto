//
//  TerminalPicture.swift
//  Zutto
//

import SwiftUI

/// The last picture of a terminal, as wide as the place it is in, from its top: one that
/// was taken over the keyboard is lower than the others.
struct TerminalPicture: View {
    let picture: Image

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                picture
                    .resizable()
                    .scaledToFit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#Preview {
    TerminalPicture(picture: Image(systemName: "terminal"))
}
