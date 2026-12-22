//
//  DemoHeaderActions.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The buttons of a group's header, which are Zutto's.
struct DemoHeaderActions: View {
    let id: DemoItem.ID
    let store: DemoStore

    var body: some View {
        Button("New Folder…", systemImage: "folder.badge.plus") {
            store.note("new folder on \(id)")
        }
        .imageScale(.large)

        Button("New Workspace", systemImage: "plus.circle") {
            store.note("new workspace on \(id)")
        }
        .imageScale(.large)
    }
}

#Preview {
    HStack {
        DemoHeaderActions(id: "mac", store: DemoStore(content: .mixed, showsOutline: true))
    }
    .labelStyle(.iconOnly)
    .padding()
}
