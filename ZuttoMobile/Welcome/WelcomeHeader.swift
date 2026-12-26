//
//  WelcomeHeader.swift
//  Zutto
//

import SwiftUI

/// Zutto's icon, its name and what it is for.
struct WelcomeHeader: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(.zuttoIcon)
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(.rect(cornerRadius: 22, style: .continuous))
                .overlay {
                    // The icon is black at its edge, and so is the screen in dark mode.
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(.separator)
                }
                .padding(.bottom, 8)
                .accessibilityHidden(true)

            Text("Welcome to Zutto")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)

            Text("Your terminals keep running on your Mac or Linux machine. Open them from your iPhone.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

#Preview {
    WelcomeHeader()
}
