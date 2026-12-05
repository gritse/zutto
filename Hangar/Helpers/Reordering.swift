//
//  Reordering.swift
//  Hangar
//

import SwiftUI

// Drag-to-reorder needs macOS 27. These wrappers apply it there and leave
// the views unchanged on earlier systems.

extension DynamicViewContent {
    /// Makes the items draggable into a new order inside a `reorderContainerWhereAvailable` container.
    @ViewBuilder
    func reorderableWhereAvailable() -> some View {
        if #available(macOS 27, *) {
            reorderable()
        } else {
            self
        }
    }
}

extension DynamicViewContent {
    /// Makes the items draggable into a new order inside a container that has several
    /// collections of them, as a list with sections has: `collection` says which one
    /// these items are.
    @ViewBuilder
    func reorderableWhereAvailable<Collection: Hashable & Sendable>(collectionID collection: Collection) -> some View {
        if #available(macOS 27, *) {
            reorderable(collectionID: collection)
        } else {
            self
        }
    }
}

extension View {
    /// Defines the container whose `reorderableWhereAvailable(collectionID:)` items can be
    /// dragged into a new order, in a container with several collections of them.
    ///
    /// SwiftUI lets an item be dropped into another collection than its own. Whether
    /// that moves anything is for `move` to say: it is told which collection the drop
    /// was in.
    ///
    /// - Parameter move: Called when a drag ends, with the ids of the moved items, the id
    ///   of the item they were dropped in front of, or `nil` when they were dropped at
    ///   the end, and the collection they were dropped in.
    @ViewBuilder
    func reorderContainerWhereAvailable<Item: Identifiable, Collection: Hashable & Sendable>(
        for item: Item.Type,
        in collection: Collection.Type,
        move: @escaping (_ ids: [Item.ID], _ target: Item.ID?, _ collection: Collection) -> Void
    ) -> some View where Item.ID: Sendable {
        if #available(macOS 27, *) {
            reorderContainer(for: item, in: collection) { difference in
                switch difference.destination.position {
                case .before(let id):
                    move(difference.sources, id, difference.destination.collectionID)

                case .end:
                    move(difference.sources, nil, difference.destination.collectionID)
                }
            }
        } else {
            self
        }
    }

    /// Defines the container whose `reorderableWhereAvailable` items can be dragged into a new order.
    ///
    /// - Parameter move: Called when a drag ends, with the ids of the moved items and the id of
    ///   the item they were dropped in front of, or `nil` when they were dropped at the end.
    @ViewBuilder
    func reorderContainerWhereAvailable<Item: Identifiable>(
        for item: Item.Type,
        move: @escaping (_ ids: [Item.ID], _ target: Item.ID?) -> Void
    ) -> some View where Item.ID: Sendable {
        if #available(macOS 27, *) {
            reorderContainer(for: item) { difference in
                switch difference.destination.position {
                case .before(let id):
                    move(difference.sources, id)

                case .end:
                    move(difference.sources, nil)
                }
            }
        } else {
            self
        }
    }
}
