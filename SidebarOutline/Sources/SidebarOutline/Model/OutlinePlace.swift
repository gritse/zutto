//
//  OutlinePlace.swift
//  SidebarOutline
//

/// Where dragged items can go. It names items and no indexes, so that a change to the
/// outline while the drag goes on cannot make it another place.
public nonisolated enum OutlinePlace<ID: Hashable & Sendable>: Equatable, Sendable {
    /// Onto an item, whose whole row is highlighted.
    case on(ID)

    /// Among the items under `parent`, or at the root for `nil`: right before `before`,
    /// or after the last one for `nil`. A line is drawn there.
    case between(parent: ID?, before: ID?)
}
