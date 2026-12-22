//
//  OutlineHeader.swift
//  SidebarOutline
//

import SwiftUI

/// A group's header with its buttons and its arrow at the end, as a sidebar's `List` has
/// them: they show while the pointer is on the header, and the header's text makes room
/// for them.
struct OutlineHeader<Row: View>: View {
    /// From the arrow to the end of the header, whose own end is 2 before the row's.
    private static var afterArrow: CGFloat { 8 }

    /// From the last button to the arrow.
    private static var beforeArrow: CGFloat { 3 }

    let row: Row
    let actions: AnyView?
    let showsActions: Bool
    let isExpanded: Bool

    /// Collapses or expands the group.
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                row
                    .modifier(OutlineHeaderText())

                if showsActions, let actions {
                    actions
                        .labelStyle(.iconOnly)
                        .buttonStyle(OutlineHeaderButtonStyle())
                }
            }

            if showsActions {
                OutlineHeaderArrow(isExpanded: isExpanded, toggle: toggle)
                    .padding(.leading, Self.beforeArrow)
                    .padding(.trailing, Self.afterArrow)
            }
        }
        .font(OutlineHeaderText.font)
    }
}

#Preview {
    let actions = AnyView(Button("New Workspace", systemImage: "plus.circle") {}.imageScale(.large))
    let name = { (name: String) in Text(name).frame(maxWidth: .infinity, alignment: .leading) }

    VStack {
        OutlineHeader(row: name("This Mac"), actions: actions, showsActions: true, isExpanded: true) {}
        OutlineHeader(row: name("Work"), actions: actions, showsActions: true, isExpanded: false) {}
        OutlineHeader(row: name("Attic"), actions: actions, showsActions: false, isExpanded: true) {}
    }
    .padding()
    .frame(width: 220)
}
