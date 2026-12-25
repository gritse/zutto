//
//  WorkspaceIconButton.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// One symbol in the grid of icons for a workspace, on a highlight while it is the
/// chosen one.
struct WorkspaceIconButton: View {
    let icon: WorkspaceIconChoice

    /// The colour the workspace's icon has, so that the grid shows what the sidebar will.
    let color: WorkspaceColor?

    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon.symbol)
                .font(.title3)
                .foregroundStyle(WorkspaceColor.iconStyle(color))
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(isSelected ? 0.15 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // A symbol's name is what Apple calls it, and is not translated.
        .accessibilityLabel(Text(verbatim: icon.symbol))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    HStack {
        ForEach(WorkspaceIconChoice.all.prefix(6), id: \.self) { icon in
            WorkspaceIconButton(icon: icon, color: .purple, isSelected: icon.symbol == "swift", action: {})
        }
    }
    .padding()
}
