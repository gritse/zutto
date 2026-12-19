//
//  TabStripContent.swift
//  Zutto
//

import ZuttoRelay

/// What an entry of the strip shows in its label: a tab's label, the two panes of a
/// split side by side, or for three panes or more the active pane's label after an
/// icon of the split's kind.
nonisolated enum TabStripContent: Equatable, Sendable {
    /// One tab: the entry's label and dot.
    case tab

    /// Two panes, in the layout's order, left or top first, each in its half,
    /// with `|` between them.
    case pair(TabStripPane, TabStripPane)

    /// Three panes or more: the entry's label and dot are the active pane's label and
    /// the most urgent dot among the panes, after an icon of how the whole tab is
    /// divided, side by side or one above the other.
    case split(CatalogSplitAxis)
}
