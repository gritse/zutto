//
//  ClaudeLogo.swift
//  Hangar
//

import SwiftUI

/// The Claude logo, drawn the way an SF Symbol is: in the color of what is around it, and
/// at the size a symbol has there. Where it comes from is in `claude-logo-NOTICE.txt`.
struct ClaudeLogo: View {
    var body: some View {
        // A symbol nobody sees takes the space, so that the logo follows the font and
        // the size of the sidebar's icons as a symbol in its place would.
        Image(systemName: "square")
            .hidden()
            .overlay {
                Image("ClaudeLogo")
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(Text("Claude Code"))
            }
    }
}

#Preview {
    HStack(spacing: 16) {
        ClaudeLogo()

        ClaudeLogo()
            .font(.title)

        ClaudeLogo()
            .font(.largeTitle)
            .foregroundStyle(.secondary)
    }
    .padding()
}
