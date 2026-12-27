//
//  ClaudeLogo.swift
//  Zutto
//

import SwiftUI

/// The Claude logo in its own colour, at the size a symbol in its place would have.
/// Where it comes from is in `claude-logo-NOTICE.txt`.
struct ClaudeLogo: View {
    private static let clay = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)

    var body: some View {
        // A symbol nobody sees takes the space, so that the logo grows with the text.
        Image(systemName: "square")
            .hidden()
            .overlay {
                Image(.claudeLogo)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Self.clay)
                    .accessibilityLabel(Text("Claude Code"))
            }
    }
}

#Preview {
    HStack(spacing: 16) {
        ClaudeLogo()

        ClaudeLogo()
            .font(.largeTitle)
    }
}
