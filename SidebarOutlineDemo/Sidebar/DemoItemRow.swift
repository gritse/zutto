//
//  DemoItemRow.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The row of any item of the demo.
struct DemoItemRow: View {
    let item: DemoItem
    let store: DemoStore

    var body: some View {
        switch item.kind {
        case .group: DemoHeader(item: item, store: store)
        case .folder: DemoFolderRow(item: item, store: store)
        case .workspace: DemoWorkspaceRow(item: item, store: store)
        }
    }
}

#Preview {
    DemoItemRow(item: DemoItem(id: "a", kind: .workspace, name: "Build server"), store: DemoStore(content: .mixed, showsOutline: true))
        .padding()
        .frame(width: 220)
}
