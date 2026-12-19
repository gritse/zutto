//
//  TabStripLayout.swift
//  Zutto
//

import CoreGraphics

/// How wide the tabs of a strip are.
nonisolated enum TabStripLayout {
    /// The narrowest a tab gets: room for its dot, about ten characters of label and the
    /// close button. Tabs that do not fit at this width make the strip scroll sideways.
    static let minimumTabWidth: CGFloat = 120

    /// How many tabs' room the entries take in all: a two-pane tab takes two.
    static func shares(of entries: [TabStripEntry]) -> Int {
        entries.map(\.shares).reduce(0, +)
    }

    /// The width of each tab when `count` tabs share a strip `width` points wide: an
    /// equal share of it, and never less than the minimum.
    static func tabWidth(sharing width: CGFloat, among count: Int) -> CGFloat {
        guard count > 0 else {
            return minimumTabWidth
        }

        return max(minimumTabWidth, width / CGFloat(count))
    }
}
