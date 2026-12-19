//
//  CatalogSplitNode+Samples.swift
//  Zutto
//

// Ready-made layouts for previews and tests. Not inside `#if DEBUG`: previews are
// compiled in release builds too.

import ZuttoRelay

nonisolated extension CatalogSplitNode {
    /// Two sessions side by side, or more, each split off the rest one above the
    /// other; one session alone is a pane.
    static func sample(_ sessions: [String]) -> CatalogSplitNode {
        guard let first = sessions.first else {
            return .pane(session: "")
        }

        guard sessions.count > 1 else {
            return .pane(session: first)
        }

        let axis: CatalogSplitAxis = sessions.count == 2 ? .horizontal : .vertical

        return .split(axis: axis, ratio: 0.5, first: .pane(session: first), second: sample(Array(sessions.dropFirst())))
    }
}
