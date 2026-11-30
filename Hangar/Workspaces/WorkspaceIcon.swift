//
//  WorkspaceIcon.swift
//  Hangar
//

import SwiftUI

/// The icon of a workspace in the sidebar: a terminal, the symbol the person chose, or
/// the Claude logo while Claude Code runs in a workspace that has the default icon. The
/// most urgent signal among its tabs is a dot on the icon's corner, the way a contact's
/// picture shows whether they are online.
struct WorkspaceIcon: View {
    /// What the icon is drawn with. The workspace decides: `Workspace.iconKind`.
    let kind: WorkspaceIconKind

    /// The colour of a symbol, or `nil` for the sidebar's own. The Claude logo keeps its
    /// own colours.
    var color: WorkspaceColor?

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
        switch kind {
        case .claudeLogo:
            ClaudeLogo()

        case .symbol(let name):
            // Decoration: the symbol says nothing a workspace's name does not.
            Image(systemName: name)
                .foregroundStyle(color.map { AnyShapeStyle($0.color) } ?? AnyShapeStyle(.tint))
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        WorkspaceIcon(kind: .symbol("terminal"), signal: nil)
        WorkspaceIcon(kind: .symbol("terminal"), color: .green, signal: nil)
        WorkspaceIcon(kind: .symbol("hammer"), color: .orange, signal: .working)
        WorkspaceIcon(kind: .symbol("brain"), signal: .needsInput)
        WorkspaceIcon(kind: .claudeLogo, signal: .idle)
        WorkspaceIcon(kind: .claudeLogo, color: .purple, signal: .working)
        WorkspaceIcon(kind: .claudeLogo, signal: .finished)
        WorkspaceIcon(kind: .claudeLogo, signal: .failed)
    }
    .font(.title2)
    .padding()
}
