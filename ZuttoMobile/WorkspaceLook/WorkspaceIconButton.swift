//
//  WorkspaceIconButton.swift
//  Zutto
//

import SwiftUI

/// One icon to choose, on a filled ground when it is the one that is chosen.
struct WorkspaceIconButton: View {
    let icon: String
    let color: Color
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button { choose() } label: {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(isChosen ? Color.white : color)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(isChosen ? color : Color.clear, in: .rect(cornerRadius: 12))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(WorkspaceIconName.name(of: icon).map { Text($0) } ?? Text(verbatim: icon))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

#Preview {
    HStack {
        WorkspaceIconButton(icon: "hammer", color: .orange, isChosen: true) {}
        WorkspaceIconButton(icon: "star", color: .orange, isChosen: false) {}
    }
}
