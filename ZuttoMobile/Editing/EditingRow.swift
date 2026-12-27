//
//  EditingRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace or a folder while the list is edited, with the system's sign for a row
/// that can be dragged, or the row of a place that has nothing.
struct EditingRow: View {
    let row: EditingItem
    let canMove: Bool

    var body: some View {
        HStack(spacing: 12) {
            switch row {
            case .item(.workspace(let workspace)):
                ListRowLabel(
                    title: workspace.label,
                    icon: ListRowIcon(of: workspace),
                    signal: nil
                )

            case .item(.folder(let folder)):
                ListRowLabel(title: folder.name, icon: .folder, signal: nil)

            case .empty:
                Text("Empty")
                    .foregroundStyle(.secondary)
            }

            if canMove, row.id.item != nil {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].items ?? []) { item in
        EditingRow(row: .item(item), canMove: true)
    }
}
