//
//  SignalSymbol.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// The symbol of a signal in its color: the dot itself, whether it stands still or fades.
struct SignalSymbol: View {
    let signal: TabSignal

    /// The point size of the symbol, which makes a dot about 8 points across.
    private static let size: CGFloat = 7

    var body: some View {
        Image(systemName: signal.symbolName)
            .font(.system(size: Self.size, weight: .bold))
            .foregroundStyle(signal.color)
    }
}

#Preview {
    HStack(spacing: 12) {
        SignalSymbol(signal: .idle)
        SignalSymbol(signal: .working)
        SignalSymbol(signal: .needsInput)
    }
    .padding()
}
