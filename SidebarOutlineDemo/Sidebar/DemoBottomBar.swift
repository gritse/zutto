//
//  DemoBottomBar.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// What is below the sidebar's rows, as Zutto has its button for a new workspace there
/// while the window has no toolbar.
struct DemoBottomBar: View {
    let store: DemoStore

    var body: some View {
        Button("New Workspace", systemImage: "plus.circle") {
            store.note("new workspace")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            // A `List` has a line of its own there.
            if store.showsOutline {
                Divider()
            }
        }
    }
}

#Preview {
    DemoBottomBar(store: DemoStore(content: .mixed, showsOutline: true))
        .frame(width: 220)
}
