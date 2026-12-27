//
//  EditingItem.swift
//  Zutto
//

import ZuttoEngine

/// A row of the list while it is edited: a workspace or a folder, or what stands in a
/// place that has neither. The system takes a drop only beside a row, so a place without
/// one could never be given anything.
enum EditingItem: Identifiable {
    case item(ListItem)
    case empty(ListPlace)

    enum ID: Hashable {
        case item(ListItem.ID)
        case empty(ListPlace)

        /// What the engine moves, or puts a thing before; `nil` for an empty place's row,
        /// before which is the end of the place.
        var item: ListItem.ID? {
            switch self {
            case .item(let id): id
            case .empty: nil
            }
        }
    }

    var id: ID {
        switch self {
        case .item(let item): .item(item.id)
        case .empty(let place): .empty(place)
        }
    }

    /// The rows of a place.
    static func rows(of items: [ListItem], at place: ListPlace) -> [EditingItem] {
        items.isEmpty ? [.empty(place)] : items.map(EditingItem.item)
    }
}
