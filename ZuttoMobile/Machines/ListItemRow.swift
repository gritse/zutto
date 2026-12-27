//
//  ListItemRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace, or a folder with what is in it.
struct ListItemRow: View {
    let item: ListItem
    let openTab: (WorkspaceTab.ID) -> Void

    var body: some View {
        switch item {
        case .workspace(let workspace): WorkspaceRow(workspace: workspace, openTab: openTab)
        case .folder(let folder): FolderRow(folder: folder, openTab: openTab)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].items ?? []) { item in
        ListItemRow(item: item) { _ in }
    }
    .environment(store)
}
