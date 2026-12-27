//
//  EditingRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace or a folder while the list is edited, or the row of a place that has
/// nothing.
struct EditingRow: View {
    let row: EditingItem
    let canChange: Bool

    var body: some View {
        switch row {
        case .item(.workspace(let workspace)):
            EditingWorkspaceRow(workspace: workspace, canChange: canChange)

        case .item(.folder(let folder)):
            EditingFolderRow(folder: folder, canChange: canChange)

        case .empty:
            Text("Empty")
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].items ?? []) { item in
        EditingRow(row: .item(item), canChange: true)
    }
    .environment(store)
}
