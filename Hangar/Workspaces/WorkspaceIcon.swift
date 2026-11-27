//
//  WorkspaceIcon.swift
//  Hangar
//

import SwiftUI

/// The icon of a workspace in the sidebar: a terminal, or the Claude logo while Claude
/// Code runs in one of its tabs. The most urgent signal among its tabs is a dot on the
/// icon's corner, the way a contact's picture shows whether they are online.
struct WorkspaceIcon: View {
    let isRunningClaudeCode: Bool

    /// What the dot says, or `nil` when the icon has no dot.
    let signal: TabSignal?

    /// How far the dot hangs over the icon's corner.
    private static let overhang: CGFloat = 3

    /// The diameter of the hole the dot sits in, a little wider than the dot.
    private static let cutout: CGFloat = 11

    var body: some View {
        icon
            // Cuts the icon away around the dot, on whatever the row is drawn over. A clip,
            // and not a blend in a compositing group, which the sidebar draws as nothing.
            .clipShape(
                WorkspaceIconCutout(diameter: signal == nil ? 0 : Self.cutout, overhang: Self.overhang + 1),
                style: FillStyle(eoFill: true)
            )
            .overlay(alignment: .bottomTrailing) {
                if let signal {
                    SignalDot(signal: signal)
                        .offset(x: Self.overhang, y: Self.overhang)
                }
            }
    }

    @ViewBuilder private var icon: some View {
        if isRunningClaudeCode {
            ClaudeLogo()
        } else {
            // Decoration: a terminal says nothing a workspace's name does not.
            Image(systemName: "terminal")
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        WorkspaceIcon(isRunningClaudeCode: false, signal: nil)
        WorkspaceIcon(isRunningClaudeCode: true, signal: .idle)
        WorkspaceIcon(isRunningClaudeCode: true, signal: .working)
        WorkspaceIcon(isRunningClaudeCode: true, signal: .needsInput)
        WorkspaceIcon(isRunningClaudeCode: true, signal: .finished)
        WorkspaceIcon(isRunningClaudeCode: true, signal: .failed)
    }
    .font(.title2)
    .padding()
}
