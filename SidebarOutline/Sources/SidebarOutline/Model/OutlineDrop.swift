//
//  OutlineDrop.swift
//  SidebarOutline
//

/// A drag over the outline, as a rule is asked where it would land.
public nonisolated struct OutlineDrop<ID: Hashable & Sendable>: Equatable, Sendable {
    /// The dragged items, in the order they are shown.
    public var dragged: [ID]

    /// The place under the pointer. Between two rows of different levels, the pointer's
    /// horizontal place says which level. It never names a dragged item to go before, and
    /// is never inside one.
    public var proposal: OutlinePlace<ID>

    /// The item whose row is under the pointer, which may be a dragged one. `nil` below the
    /// last row. A place between two rows is proposed from either of them.
    public var over: ID?

    /// Whether the pointer is over the upper half of the row under it.
    public var isInUpperHalf: Bool

    public init(dragged: [ID], proposal: OutlinePlace<ID>, over: ID?, isInUpperHalf: Bool) {
        self.dragged = dragged
        self.proposal = proposal
        self.over = over
        self.isInUpperHalf = isInUpperHalf
    }
}
