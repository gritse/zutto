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

    /// How far the halo reaches beyond the dot.
    private static let haloWidth: CGFloat = 2

    /// With Reduce Motion on, a working dot stands still: its color alone says it.
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        SignalSymbol(signal: signal)
            // One dot shows at a time: the edges of two add up to a rim. The one that
            // stands still keeps its room.
            .opacity(pulses ? 0 : 1)
            .overlay {
                // SwiftUI animates nothing here, as that costs a pass over the whole
                // window for each frame.
                if pulses {
                    FadingDot(signal: signal)
                        .allowsHitTesting(false)
                }
            }
            .background {
                // Outside the dot's own frame, so that every signal takes the same space.
                Circle()
                    .fill(signal.color.opacity(0.3))
                    .padding(-Self.haloWidth)
                    .opacity(signal.hasHalo ? 1 : 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(Text(signal.label))
    }

    private var pulses: Bool {
        signal.pulses(reducingMotion: reducesMotion)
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
