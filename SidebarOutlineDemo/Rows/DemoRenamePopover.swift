//
//  DemoRenamePopover.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// What is in the rename popover of a row: Zutto's own.
struct DemoRenamePopover: View {
    let id: DemoItem.ID
    let store: DemoStore

    var body: some View {
        RenamePopover(text: store.item(id)?.name ?? "", placeholder: id) {
            store.rename(id, to: $0)
        }
        .onAppear {
            store.note("rename began \(id)")
        }
        .onDisappear {
            store.note("rename ended \(id)")
        }
    }
}

#Preview {
    DemoRenamePopover(id: "w1", store: DemoStore(content: .mixed, showsOutline: true))
}
