//
//  WorkspaceIconPopover.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// The content of the popover that changes a workspace's icon: a grid of symbols, a row
/// of colours, and a button that gives the workspace back its default icon. A choice
/// applies at once, and the popover stays open until it is dismissed.
struct WorkspaceIconPopover: View {
    /// The icon the workspace has, or `nil` for the default terminal.
    let icon: WorkspaceIconChoice?

    /// The colour its icon has, or `nil` for the sidebar's own colour.
    let color: WorkspaceColor?

    let chooseIcon: (WorkspaceIconChoice) -> Void
    let chooseColor: (WorkspaceColor?) -> Void

    /// Gives the workspace back the terminal icon in the sidebar's own colour.
    let reset: () -> Void

    private static let columns = Array(repeating: GridItem(.fixed(30), spacing: 4), count: 8)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Self.columns, spacing: 4) {
                ForEach(WorkspaceIconChoice.all, id: \.self) { choice in
                    WorkspaceIconButton(icon: choice, color: color, isSelected: choice == icon) {
                        chooseIcon(choice)
                    }
                }
            }

            Divider()

            HStack(spacing: 6) {
                WorkspaceColorSwatch(color: nil, isSelected: color == nil) {
                    chooseColor(nil)
                }

                ForEach(WorkspaceColor.allCases, id: \.self) { choice in
                    WorkspaceColorSwatch(color: choice, isSelected: choice == color) {
                        chooseColor(choice)
                    }
                }

                Spacer()

                Button("Default", action: reset)
                    .buttonStyle(.borderless)
            }
        }
        .padding(12)
    }
}

#Preview("Default") {
    WorkspaceIconPopover(icon: nil, color: nil, chooseIcon: { _ in }, chooseColor: { _ in }, reset: {})
}

#Preview("Chosen") {
    WorkspaceIconPopover(
        icon: WorkspaceIconChoice(symbol: "hammer"),
        color: .orange,
        chooseIcon: { _ in },
        chooseColor: { _ in },
        reset: {}
    )
}
