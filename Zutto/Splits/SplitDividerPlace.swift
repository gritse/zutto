//
//  SplitDividerPlace.swift
//  Zutto
//

import CoreGraphics
import ZuttoRelay

/// A divider of the pane area: the node of a split it divides, where that node is in
/// the unit square, and the arithmetic that puts the divider in an area of points and
/// reads a drag in it.
nonisolated struct SplitDividerPlace: Identifiable, Equatable, Sendable {
    /// The split's id.
    let split: String

    /// The node it divides, from the root.
    let path: [SplitBranch]

    /// Side by side, the divider standing, or one above the other, lying.
    let axis: CatalogSplitAxis

    /// The node's room, in the unit square of the pane area.
    let rect: CGRect

    /// What the node's first part takes of its room.
    let ratio: Double

    var id: [SplitBranch] {
        path
    }

    /// Whether the divider stands, between panes side by side.
    var isStanding: Bool {
        axis == .horizontal
    }

    /// The node's room in an area of points.
    func node(in area: CGSize) -> CGRect {
        CGRect(x: rect.minX * area.width, y: rect.minY * area.height, width: rect.width * area.width, height: rect.height * area.height)
    }

    /// The size of the divider's strip that takes the pointer, `grip` points across it.
    func size(in area: CGSize, grip: CGFloat) -> CGSize {
        let node = node(in: area)

        return isStanding ? CGSize(width: grip, height: node.height) : CGSize(width: node.width, height: grip)
    }

    /// The length of its line, across the node.
    func length(in area: CGSize) -> CGFloat {
        let node = node(in: area)

        return isStanding ? node.height : node.width
    }

    /// Where its middle is in an area of points: its line on the whole point the
    /// panes on both sides meet at (`ShownPane.frame(in:)`).
    func center(in area: CGSize) -> CGPoint {
        let node = node(in: area)

        return isStanding
            ? CGPoint(x: (node.minX + node.width * ratio).rounded(), y: node.midY)
            : CGPoint(x: node.midX, y: (node.minY + node.height * ratio).rounded())
    }

    /// The ratio a drag at a point of the area asks for.
    func ratio(at point: CGPoint, in area: CGSize) -> Double {
        let node = node(in: area)

        return isStanding ? (point.x - node.minX) / node.width : (point.y - node.minY) / node.height
    }
}
