//
//  ClaudeLogo.swift
//  Zutto
//

import SwiftUI

/// The Claude logo in its own colour or another, at the size a symbol in its place would have.
/// Where it comes from is in `license-Claude logo.txt`.
struct ClaudeLogo: View {
    /// Its own colour.
    static let clay = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)

    var color = Self.clay

    var body: some View {
        // A symbol nobody sees takes the space, so that the logo grows with the text.
        Image(systemName: "square")
            .hidden()
            .overlay {
                Image(.claudeLogo)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(color)
                    .accessibilityLabel(Text("Claude Code"))
            }
    }
}

#Preview {
    HStack(spacing: 16) {
        ClaudeLogo()

        ClaudeLogo(color: .purple)
            .font(.largeTitle)
    }
}
