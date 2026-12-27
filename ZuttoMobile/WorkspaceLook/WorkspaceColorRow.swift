//
//  WorkspaceColorRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The colours a workspace's icon can have, in one row, with a ring around the chosen one.
struct WorkspaceColorRow: View {
    @Binding var color: WorkspaceColor?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(WorkspaceColor.allCases, id: \.self) { choice in
                Button { color = choice } label: {
                    Circle()
                        .fill(choice.color)
                        .padding(4)
                        .overlay {
                            if choice == color {
                                Circle()
                                    .strokeBorder(.secondary, lineWidth: 2.5)
                            }
                        }
                        .frame(maxWidth: 36)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(choice.name))
                .accessibilityAddTraits(choice == color ? .isSelected : [])
            }
        }
    }
}

#Preview {
    @Previewable @State var color: WorkspaceColor? = .blue

    Form {
        WorkspaceColorRow(color: $color)
    }
}
