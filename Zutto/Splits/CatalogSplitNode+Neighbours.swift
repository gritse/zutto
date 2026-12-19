//
//  CatalogSplitNode+Neighbours.swift
//  Zutto
//

import CoreGraphics
import ZuttoRelay

// Which pane borders another on a side, by their rooms in the unit square: the one
// that shares the longest edge with it there, the first in the layout's order on a tie.
// Move Pane and the four directions of Select Pane both go by it.

nonisolated extension CatalogSplitNode {
    /// The session of the pane that borders a pane on a side, or `nil` when none does.
    func neighbour(of session: String, toward direction: PaneDirection) -> String? {
        let frames = paneFrames()

        guard let rect = frames.first(where: { $0.session == session })?.rect else {
            return nil
        }

        var best: (session: String, shared: CGFloat)?

        for other in frames where other.session != session {
            let shared = Self.sharedEdge(of: rect, and: other.rect, toward: direction)

            guard shared > Self.tolerance, shared > (best?.shared ?? 0) + Self.tolerance else {
                continue
            }

            best = (other.session, shared)
        }

        return best?.session
    }

    /// How long the edge is that `other` shares with `rect` on that side of it, or 0
    /// when it does not lie against that side.
    private static func sharedEdge(of rect: CGRect, and other: CGRect, toward direction: PaneDirection) -> CGFloat {
        let touches: Bool
        let overlap: CGFloat

        switch direction {
        case .left:
            touches = abs(other.maxX - rect.minX) < tolerance
            overlap = min(rect.maxY, other.maxY) - max(rect.minY, other.minY)

        case .right:
            touches = abs(other.minX - rect.maxX) < tolerance
            overlap = min(rect.maxY, other.maxY) - max(rect.minY, other.minY)

        case .up:
            touches = abs(other.maxY - rect.minY) < tolerance
            overlap = min(rect.maxX, other.maxX) - max(rect.minX, other.minX)

        case .down:
            touches = abs(other.minY - rect.maxY) < tolerance
            overlap = min(rect.maxX, other.maxX) - max(rect.minX, other.minX)
        }

        return touches ? max(overlap, 0) : 0
    }

    /// What two edges may differ by and still be one, as ratios are kept to three
    /// decimals and multiplied.
    private static let tolerance: CGFloat = 0.000_1
}
