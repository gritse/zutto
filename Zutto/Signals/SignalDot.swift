//
//  SignalDot.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// The dot that says what the program in a tab is doing. It is on the tab in front of its
/// label, and on the corner of a workspace's icon in the sidebar.
struct SignalDot: View {
    let signal: TabSignal

    /// The point size of the symbol, which makes a dot about 8 points across.
    private static let size: CGFloat = 7

    /// How far the halo reaches beyond the dot.
    private static let haloWidth: CGFloat = 2

    /// The pulse of a working dot at half the system's speed, which reads as breathing
    /// and not as blinking.
    private static let pulse = SymbolEffectOptions.repeating.speed(0.5)

    /// With Reduce Motion on, a working dot stands still: its color alone says it.
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Image(systemName: signal.symbolName)
            .font(.system(size: Self.size, weight: .bold))
            .foregroundStyle(signal.color)
            .symbolEffect(.pulse, options: Self.pulse, isActive: signal.isPulsing && !reducesMotion)
            .background {
                // Outside the dot's own frame, so that every signal takes the same space.
                Circle()
                    .fill(signal.color.opacity(0.3))
                    .padding(-Self.haloWidth)
                    .opacity(signal.hasHalo ? 1 : 0)
            }
            .accessibilityLabel(Text(signal.label))
    }
}

#Preview {
    HStack(spacing: 12) {
        SignalDot(signal: .idle)
        SignalDot(signal: .working)
        SignalDot(signal: .needsInput)
        SignalDot(signal: .finished)
        SignalDot(signal: .failed)
    }
    .padding()
}
