//
//  CatalogSplitNode+Arranging.swift
//  Zutto
//

import ZuttoRelay

// What the window makes of a split's layout before it asks the agent for it.

nonisolated extension CatalogSplitNode {
    /// A layout of a pane and a new one beside it, half the room each.
    static func pair(_ pane: String, _ new: String, direction: PaneDirection) -> CatalogSplitNode {
        let old = CatalogSplitNode.pane(session: pane)
        let added = CatalogSplitNode.pane(session: new)
        let axis: CatalogSplitAxis = direction == .right || direction == .left ? .horizontal : .vertical

        switch direction {
        case .right, .down:
            return .split(axis: axis, ratio: 0.5, first: old, second: added)

        case .left, .up:
            return .split(axis: axis, ratio: 0.5, first: added, second: old)
        }
    }

    /// The layout with a new pane beside one, which shares that pane's room with it,
    /// half each; a session that is no pane of it leaves it as it is.
    func inserting(_ new: String, beside pane: String, direction: PaneDirection) -> CatalogSplitNode {
        switch self {
        case .pane(let session):
            return session == pane ? .pair(pane, new, direction: direction) : self

        case .split(let axis, let ratio, let first, let second):
            return .split(
                axis: axis,
                ratio: ratio,
                first: first.inserting(new, beside: pane, direction: direction),
                second: second.inserting(new, beside: pane, direction: direction)
            )
        }
    }
}
