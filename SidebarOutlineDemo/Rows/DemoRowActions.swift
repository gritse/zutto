//
//  DemoRowActions.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The buttons of a row in the outline, which are Zutto's: a group's header has two, a
/// folder one, a workspace none.
struct DemoRowActions: View {
    let item: DemoItem
    let store: DemoStore

    var body: some View {
        switch item.kind {
        case .group:
            DemoHeaderActions(id: item.id, store: store)

        case .folder:
            Button("New Workspace in Folder", systemImage: "plus.circle") {
                store.note("new workspace in \(item.id)")
            }
            .imageScale(.large)

        case .workspace:
            EmptyView()
        }
    }
}

#Preview {
    HStack {
        DemoRowActions(item: DemoItem(id: "A", kind: .folder, name: "A"), store: DemoStore(content: .mixed, showsOutline: true))
    }
    .labelStyle(.iconOnly)
    .padding()
}
