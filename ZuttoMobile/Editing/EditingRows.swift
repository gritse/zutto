//
//  EditingRows.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What is at one place of a machine's list, to drag.
///
/// The rows can be dragged also while their machine takes no changes, and are the same ones
/// then: were they others, a connection that goes under a drag would take the dragged row
/// away, which can end the app (`View+HoldingLists`). A drop that comes too late fails as any
/// change does, and the failure's notice says so.
struct EditingRows: View {
    let items: [ListItem]
    let place: ListPlace

    /// Whether the machine takes changes now: the rows have their buttons only then.
    let canChange: Bool

    /// Whether the list is how it is now.
    let isReached: Bool

    var body: some View {
        ForEach(EditingItem.rows(of: items, at: place)) { row in
            EditingRow(row: row, canChange: canChange)
                .environment(\.isReached, isReached)
        }
        .reorderable(collectionID: place)
    }
}
