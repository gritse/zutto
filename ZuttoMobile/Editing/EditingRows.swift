//
//  EditingRows.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What is at one place of a machine's list, to drag. Nothing is dragged on a machine
/// that takes no changes now.
struct EditingRows: View {
    let items: [ListItem]
    let place: ListPlace
    let canMove: Bool

    var body: some View {
        if canMove {
            ForEach(EditingItem.rows(of: items, at: place)) { row in
                EditingRow(row: row, canMove: true)
            }
            .reorderable(collectionID: place)
        } else {
            ForEach(EditingItem.rows(of: items, at: place)) { row in
                EditingRow(row: row, canMove: false)
            }
        }
    }
}
