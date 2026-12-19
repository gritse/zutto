//
//  CatalogSplitNode+Arranging.swift
//  Zutto
//

import ZuttoRelay

// What the window makes of a split's layout before it asks the agent for it: a new pane
// beside one, a pane moved toward a side, two layouts joined.

nonisolated extension CatalogSplitNode {
    /// A layout of a pane and a new one beside it, half the room each.
    static func pair(_ pane: String, _ new: String, direction: PaneDirection) -> CatalogSplitNode {
        joining(.pane(session: pane), with: .pane(session: new), toward: direction)
    }

    /// Two layouts side by side or one above the other, half the room each, `added` on
    /// the side the direction names.
    static func joining(_ layout: CatalogSplitNode, with added: CatalogSplitNode, toward direction: PaneDirection) -> CatalogSplitNode {
        let axis: CatalogSplitAxis = direction == .right || direction == .left ? .horizontal : .vertical

        switch direction {
        case .right, .down:
            return .split(axis: axis, ratio: 0.5, first: layout, second: added)

        case .left, .up:
            return .split(axis: axis, ratio: 0.5, first: added, second: layout)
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

    /// The layout with two panes in each other's place.
    func swapping(_ one: String, _ other: String) -> CatalogSplitNode {
        switch self {
        case .pane(let session):
            if session == one {
                return .pane(session: other)
            }

            return session == other ? .pane(session: one) : self

        case .split(let axis, let ratio, let first, let second):
            return .split(axis: axis, ratio: ratio, first: first.swapping(one, other), second: second.swapping(one, other))
        }
    }

    /// The layout with a pane taken out, the node it was in replaced by the other one;
    /// `nil` when it was the only pane.
    func removing(_ session: String) -> CatalogSplitNode? {
        keeping { $0 != session }
    }

    /// Move Pane's one rule: the pane swaps places with the pane that borders it on
    /// that side, and with none there it is taken out and put along that whole side of
    /// the tab, half the room. A session that is no pane of it leaves it as it is.
    func moving(_ session: String, toward direction: PaneDirection) -> CatalogSplitNode {
        guard sessions.contains(session), !isAlongTheWholeSide(session, direction) else {
            return self
        }

        if let neighbour = neighbour(of: session, toward: direction) {
            return swapping(session, neighbour)
        }

        guard let rest = removing(session) else {
            return self
        }

        return Self.joining(rest, with: .pane(session: session), toward: direction)
    }

    /// Whether a pane is the whole side of the layout already, where Move Pane would
    /// put it: the root's part on that side, by itself.
    private func isAlongTheWholeSide(_ session: String, _ direction: PaneDirection) -> Bool {
        guard case .split(let axis, _, let first, let second) = self else {
            return false
        }

        switch direction {
        case .left: return axis == .horizontal && first == .pane(session: session)
        case .right: return axis == .horizontal && second == .pane(session: session)
        case .up: return axis == .vertical && first == .pane(session: session)
        case .down: return axis == .vertical && second == .pane(session: session)
        }
    }
}
