//
//  WorkspaceIcon.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// The icon of a workspace in the sidebar: a terminal, the symbol the person chose, or
/// the Claude logo while Claude Code runs in a workspace that has the default icon. The
/// most urgent signal among its tabs is a dot on the icon's corner, the way a contact's
/// picture shows whether they are online.
struct WorkspaceIcon: View {
    /// What the icon is drawn with. The workspace decides: `Workspace.iconKind`.
    let kind: WorkspaceIconKind

    /// The colour of a symbol or of the Claude logo, or `nil` for the sidebar's own.
    var color: WorkspaceColor?

    /// What the dot says, or `nil` when the icon has no dot.
    let signal: TabSignal?

    var body: some View {
        icon
            .signalDotOnCorner(signal)
    }

    @ViewBuilder private var icon: some View {
        switch kind {
        case .claudeLogo:
            ClaudeLogo()
                .foregroundStyle(WorkspaceColor.iconStyle(color))

        case .symbol(let name):
            // Decoration: the symbol says nothing a workspace's name does not.
            Image(systemName: name)
                .foregroundStyle(WorkspaceColor.iconStyle(color))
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
