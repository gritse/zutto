//
//  OutlineRowLayout.swift
//  SidebarOutline
//

import SwiftUI

/// A row that is no header, with its buttons at its trailing edge while they show. They are
/// where the row's badge is otherwise, which is not drawn meanwhile (`OutlineBadge`), and
/// what is before them makes room. Nothing else in the row moves, and the row keeps its
/// height.
struct OutlineRowLayout<Row: View>: View {
    let row: Row

    /// The buttons, or `nil` while none show.
    let actions: AnyView?

    var body: some View {
        HStack(alignment: .capitalsCenter, spacing: 0) {
            row
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.outlineHidesBadge, actions != nil)

            if let actions {
                HStack(spacing: OutlineButtons.spacing) {
                    OutlineButtons(actions: actions)
                }
                .fixedSize()
                // They have no part in the row's height, however low the row is.
                .frame(height: 0)
                .padding(.leading, OutlineButtons.spaceBefore)
                .padding(.trailing, OutlineBadge.spaceAfter)
            }
        }
    }
}

#Preview {
    let actions = AnyView(Button("New Workspace", systemImage: "plus.circle") {}.imageScale(.large))
    let name = Text("Infra").outlineBadge(Text("3"))

    VStack {
        OutlineRowLayout(row: name, actions: nil)
        OutlineRowLayout(row: name, actions: actions)
    }
    .padding()
    .frame(width: 220)
}
