//
//  WorkspaceColorSwatch.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// One colour in the row of colours for a workspace's icon: a round dot, with a ring
/// around it while it is the chosen one. Without a colour it stands for the sidebar's
/// own, and is drawn as "none": an empty circle with a line through it.
struct WorkspaceColorSwatch: View {
    /// The colour, or `nil` for the sidebar's own colour.
    let color: WorkspaceColor?

    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            dot
                .frame(width: 16, height: 16)
                .padding(3)
                .overlay {
                    Circle()
                        .strokeBorder(.primary, lineWidth: 1.5)
                        .opacity(isSelected ? 1 : 0)
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(Text(color?.label ?? "Sidebar Color"))
        .accessibilityLabel(Text(color?.label ?? "Sidebar Color"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var dot: some View {
        if let color {
            Circle()
                .fill(color.color)
        } else {
            Image(systemName: "circle.slash")
                .resizable()
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    HStack {
        WorkspaceColorSwatch(color: nil, isSelected: true, action: {})

        ForEach(WorkspaceColor.allCases, id: \.self) { color in
            WorkspaceColorSwatch(color: color, isSelected: color == .green, action: {})
        }
    }
    .padding()
}
