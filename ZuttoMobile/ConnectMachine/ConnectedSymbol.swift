//
//  ConnectedSymbol.swift
//  Zutto
//

import SwiftUI

/// The checkmark of a machine that was just added: it draws itself and springs into
/// place, which Reduce Motion leaves out.
struct ConnectedSymbol: View {
    var size: CGFloat = 88

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: size))
            .foregroundStyle(.green)
            .symbolEffect(.drawOn, isActive: isWaiting)
            .scaleEffect(isWaiting ? 0.4 : 1)
            .animation(.spring(duration: 0.55, bounce: 0.5), value: isShown)
            .onAppear {
                isShown = true
            }
    }

    private var isWaiting: Bool {
        !reduceMotion && !isShown
    }
}

#Preview {
    ConnectedSymbol()
}
