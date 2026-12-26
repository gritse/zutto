//
//  WelcomeScreen.swift
//  Zutto
//

import SwiftUI

/// What the app shows while it has no machine: what Zutto is, in a few words, and the
/// one thing to do next. It is there at the first launch, and again once the last
/// machine was removed.
struct WelcomeScreen: View {
    let addMachine: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                WelcomeHeader()
                WelcomePoints()
                WelcomeRequirement()
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .safeAreaBar(edge: .bottom) {
            AddMachineButton(add: addMachine)
        }
    }
}

#Preview {
    WelcomeScreen {}
}
