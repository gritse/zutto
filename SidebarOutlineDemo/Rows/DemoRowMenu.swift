//
//  DemoRowMenu.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The menu of an item, or for `nil` of the empty space below the rows.
struct DemoRowMenu: View {
    let id: DemoItem.ID?
    let store: DemoStore

    var body: some View {
        if let id, let item = store.groups.node(id)?.item {
            switch item.kind {
            case .group:
                Button("New Workspace on \(id)") {
                    store.note("new workspace on \(id)")
                }

            case .folder:
                Button("Rename \(id)…") {
                    store.popover = .rename(id)
                }

                Button("Delete \(id)") {
                    store.remove(id)
                }

            case .workspace:
                Button("Rename \(id)…") {
                    store.popover = .rename(id)
                }

                Button("Change Icon of \(id)…") {
                    store.popover = .icon(id)
                }
            }
        } else {
            Button("New Folder…") {
                store.note("new folder")
            }
        }
    }
}

#Preview {
    Menu("Folder") {
        DemoRowMenu(id: "A", store: DemoStore(content: .mixed, showsOutline: true))
    }
    .padding()
}
