//
//  CatalogSplitNode+Frames.swift
//  Zutto
//

import CoreGraphics
import ZuttoRelay

// Where a split's panes and dividers are, as plain arithmetic in the unit square, and
// a ratio set at one node.

nonisolated extension CatalogSplitNode {
    /// The room of each pane, by its session, in the layout's order.
    func paneFrames(in rect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> [(session: String, rect: CGRect)] {
        switch self {
        case .pane(let session):
            return [(session, rect)]

        case .split(let axis, let ratio, let first, let second):
            let (one, two) = Self.divide(rect, axis: axis, ratio: ratio)

            return first.paneFrames(in: one) + second.paneFrames(in: two)
        }
    }

    /// Where each divider is: one for each node that splits.
    func dividers(of split: String, in rect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), at path: [SplitBranch] = []) -> [SplitDividerPlace] {
        guard case .split(let axis, let ratio, let first, let second) = self else {
            return []
        }

        let (one, two) = Self.divide(rect, axis: axis, ratio: ratio)
        let place = SplitDividerPlace(split: split, path: path, axis: axis, rect: rect, ratio: ratio)

        return [place] + first.dividers(of: split, in: one, at: path + [.first]) + second.dividers(of: split, in: two, at: path + [.second])
    }

    /// The layout with the ratio of the node at a path set, kept as the catalog keeps a
    /// ratio; a path that leads to no split changes nothing.
    func settingRatio(_ ratio: Double, at path: [SplitBranch]) -> CatalogSplitNode {
        guard case .split(let axis, let current, let first, let second) = self else {
            return self
        }

        guard let step = path.first else {
            return .split(axis: axis, ratio: Self.keptRatio(ratio), first: first, second: second)
        }

        let rest = Array(path.dropFirst())

        switch step {
        case .first:
            return .split(axis: axis, ratio: current, first: first.settingRatio(ratio, at: rest), second: second)

        case .second:
            return .split(axis: axis, ratio: current, first: first, second: second.settingRatio(ratio, at: rest))
        }
    }

    /// A room cut in two, the first part taking `ratio` of it: left and right, or top
    /// and bottom.
    private static func divide(_ rect: CGRect, axis: CatalogSplitAxis, ratio: Double) -> (CGRect, CGRect) {
        switch axis {
        case .horizontal:
            let width = rect.width * ratio

            return (
                CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height),
                CGRect(x: rect.minX + width, y: rect.minY, width: rect.width - width, height: rect.height)
            )

        case .vertical:
            let height = rect.height * ratio

            return (
                CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height),
                CGRect(x: rect.minX, y: rect.minY + height, width: rect.width, height: rect.height - height)
            )
        }
    }
}
