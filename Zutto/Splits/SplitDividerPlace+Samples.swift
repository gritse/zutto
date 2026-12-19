//
//  SplitDividerPlace+Samples.swift
//  Zutto
//

// Ready-made dividers for previews and tests. Not inside `#if DEBUG`: previews are
// compiled in release builds too.

import CoreGraphics
import ZuttoRelay

nonisolated extension SplitDividerPlace {
    /// The divider between two panes side by side, half the room each.
    static let sample = SplitDividerPlace(split: "", path: [], axis: .horizontal, rect: CGRect(x: 0, y: 0, width: 1, height: 1), ratio: 0.5)
}
