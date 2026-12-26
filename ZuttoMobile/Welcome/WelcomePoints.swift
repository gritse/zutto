//
//  WelcomePoints.swift
//  Zutto
//

import SwiftUI

/// The three things Zutto does on a phone.
struct WelcomePoints: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            WelcomePoint(
                symbol: "rectangle.stack",
                title: "All your tabs",
                text: "See the workspaces and tabs of every machine in one place."
            )

            WelcomePoint(
                symbol: "exclamationmark.bubble",
                title: "What needs you",
                text: "Spot the tab whose program is waiting for your answer."
            )

            WelcomePoint(
                symbol: "keyboard",
                title: "Pick up where you left off",
                text: "Open a tab and type, in the same session as on your desk."
            )
        }
    }
}

#Preview {
    WelcomePoints()
        .padding()
}
