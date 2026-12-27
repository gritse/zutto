//
//  SignalSymbol.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a program does, as a symbol that is told apart by its shape and not by its
/// colour alone. A program that only waits has none: what is left is what matters.
struct SignalSymbol: View {
    @Environment(\.isReached) private var isReached

    let signal: TabSignal

    var body: some View {
        if signal == .working {
            Image(systemName: "ellipsis")
                .symbolEffect(.variableColor.iterative, isActive: isReached)
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text(signal.words))
        } else if let name = signal.symbolName {
            Image(systemName: name)
                .foregroundStyle(signal.color)
                .accessibilityLabel(Text(signal.words))
        }
    }
}

#Preview {
    HStack(spacing: 24) {
        ForEach(TabSignal.allCases, id: \.self) { signal in
            SignalSymbol(signal: signal)
        }
    }
}
