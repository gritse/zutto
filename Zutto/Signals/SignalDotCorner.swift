//
//  SignalDotCorner.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// A signal as a dot on the bottom trailing corner of an icon, the way a contact's
/// picture shows whether they are online: the icon is cut away around the dot, on
/// whatever the row is drawn over. A workspace's icon and a folder's have it alike.
///
/// The icon keeps one structure whether it has a dot or not, so that a row whose dot
/// comes and goes changes in place: only the hole's size and the overlay change.
struct SignalDotCorner: ViewModifier {
    /// What the dot says, or `nil` for no dot.
    let signal: TabSignal?

    /// How far the dot hangs over the icon's corner.
    private static let overhang: CGFloat = 3

    /// The diameter of the hole the dot sits in, a little wider than the dot.
    private static let cutout: CGFloat = 11

    func body(content: Content) -> some View {
        content
            // A clip, and not a blend in a compositing group, which the sidebar draws as
            // nothing.
            .clipShape(
                SignalDotCutout(diameter: signal == nil ? 0 : Self.cutout, overhang: Self.overhang + 1),
                style: FillStyle(eoFill: true)
            )
            .overlay(alignment: .bottomTrailing) {
                if let signal {
                    SignalDot(signal: signal)
                        .offset(x: Self.overhang, y: Self.overhang)
                }
            }
    }
}

extension View {
    /// Puts a signal's dot on the icon's corner, or none for `nil`.
    func signalDotOnCorner(_ signal: TabSignal?) -> some View {
        modifier(SignalDotCorner(signal: signal))
    }
}

#Preview {
    HStack(spacing: 16) {
        Image(systemName: "terminal").signalDotOnCorner(nil)
        Image(systemName: "terminal").signalDotOnCorner(.needsInput)
        Image(systemName: "folder").signalDotOnCorner(.finished)
    }
    .font(.title2)
    .padding()
}
