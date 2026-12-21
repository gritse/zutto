//
//  OutlineStep.swift
//  SidebarOutline
//

/// One change to an outline. Steps are taken one after the other: each index is among the
/// items as the steps before it left them.
nonisolated enum OutlineStep<ID: Hashable & Sendable>: Equatable, Sendable {
    /// Takes an item away, with what is under it.
    case remove(ID)

    /// Adds an item with nothing under it.
    case insert(ID, at: Int, under: ID?)

    /// Puts an item somewhere else, with what is under it. The index counts once the item
    /// is taken out.
    case move(ID, to: Int, under: ID?)
}

nonisolated extension OutlineTree {
    mutating func take(_ step: OutlineStep<ID>) {
        switch step {
        case .remove(let id):
            remove(id)

        case .insert(let id, let index, let parent):
            insert(id, at: index, under: parent)

        case .move(let id, let index, let parent):
            move(id, to: index, under: parent)
        }
    }
}
