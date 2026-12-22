//
//  OutlineHeader.swift
//  SidebarOutline
//

import SwiftUI

/// A group's header with its buttons before the arrow, as a sidebar's `List` has them: they
/// come and go with the arrow, and the header's text makes room for them.
struct OutlineHeader<Row: View>: View {
    let row: Row
    let actions: AnyView?
    let showsActions: Bool

    var body: some View {
        HStack(spacing: 8) {
            row
                .modifier(OutlineHeaderText())

            if showsActions, let actions {
                actions
                    .labelStyle(.iconOnly)
                    .buttonStyle(OutlineHeaderButtonStyle())
            }
        }
        .font(OutlineHeaderText.font)
        .padding(.trailing, showsActions ? 3 : 0)
    }
}

#Preview {
    let actions = AnyView(Button("New Workspace", systemImage: "plus.circle") {}.imageScale(.large))

    VStack {
        OutlineHeader(row: Text("This Mac").frame(maxWidth: .infinity, alignment: .leading), actions: actions, showsActions: true)
        OutlineHeader(row: Text("Attic").frame(maxWidth: .infinity, alignment: .leading), actions: actions, showsActions: false)
    }
    .padding()
    .frame(width: 220)
}
