//
//  Workspace+Splits.swift
//  Zutto
//

import ZuttoRelay

// A workspace's tabs as its splits group them: the strip's entries, each a tab alone
// or the panes of a split, and the panes on screen. A split stands in the strip where
// the earliest of its tabs stands; its other tabs' places are skipped. Every pane is
// an ordinary tab, and `selectedTab` is the focused pane.

nonisolated extension Workspace {
    /// The catalog's session of a tab, by which its splits name it.
    func session(of tab: WorkspaceTab.ID) -> String? {
        tabs[id: tab]?.relay?.session?.name
    }

    /// The tab of a session of the catalog, when it has one here.
    func tab(ofSession session: String) -> WorkspaceTab.ID? {
        tabs.first { $0.relay?.session?.name == session }?.id
    }

    /// The split a tab is a pane of, or `nil` for a tab of its own.
    func split(of tab: WorkspaceTab.ID) -> CatalogSplit? {
        guard let session = session(of: tab) else {
            return nil
        }

        return splits.first { $0.sessions.contains(session) }
    }

    /// The tabs of a split's panes, in the layout's order: those that are here.
    func panes(of split: CatalogSplit) -> [WorkspaceTab.ID] {
        split.sessions.compactMap(tab(ofSession:))
    }

    /// The strip's entries, in order: each where its earliest tab stands.
    var entries: [TabEntry] {
        var placed: Set<WorkspaceTab.ID> = []
        var entries: [TabEntry] = []

        for tab in tabs where !placed.contains(tab.id) {
            let panes = split(of: tab.id).map(panes(of:)) ?? [tab.id]
            let grouped = panes.count > 1 ? panes : [tab.id]

            placed.formUnion(grouped)
            entries.append(TabEntry(id: tab.id, panes: grouped))
        }

        return entries
    }

    /// The entry a tab is in, or `nil` for a tab that is not here.
    func entry(of tab: WorkspaceTab.ID) -> TabEntry? {
        entries.first { $0.panes.contains(tab) }
    }

    /// The pane of an entry that takes the focus when the entry is chosen: the focused
    /// one, else the one focused last there in this run, else the one it had focused
    /// when the layout was saved, else the first in the layout's order.
    func activePane(of entry: TabEntry) -> WorkspaceTab.ID {
        if let selectedTab, entry.panes.contains(selectedTab) {
            return selectedTab
        }

        let recent = recentTabs.ids.first(where: entry.panes.contains)

        return recent ?? entry.panes.first(where: keptActivePanes.contains) ?? entry.panes.first ?? entry.id
    }

    /// The id of the focused tab's entry, which the strip keeps in view.
    var selectedEntry: WorkspaceTab.ID? {
        selectedTab.flatMap(entry(of:))?.id
    }

    /// The panes on screen: the panes of the focused tab's entry, in the layout's
    /// order, or none without a focused tab.
    var shownTabs: [WorkspaceTab.ID] {
        selectedTab.flatMap(entry(of:))?.panes ?? []
    }

    /// The tabs the selection returns to when `tab` goes, the most recent first: the
    /// other panes of its split before any other tab, the one focused last there
    /// first.
    func recentTabs(goingFrom tab: WorkspaceTab.ID?) -> [WorkspaceTab.ID] {
        let recent = recentTabs.ids

        guard let tab, let split = split(of: tab) else {
            return recent
        }

        let siblings = panes(of: split).filter { $0 != tab }
        let first = recent.filter(siblings.contains) + siblings.filter { !recent.contains($0) }

        return first + recent.filter { !siblings.contains($0) }
    }

    /// The splits of a catalog's view as a workspace with these tabs shows them: each
    /// with only the panes whose sessions have tabs here, and none left with fewer than
    /// two, as between two events a tab may be gone before its split says so.
    static func shownSplits(_ splits: [CatalogSplit], among tabs: [WorkspaceTab]) -> [CatalogSplit] {
        let sessions = Set(tabs.compactMap { $0.relay?.session?.name })

        return splits.compactMap { split in
            guard let layout = split.layout.keeping({ sessions.contains($0) }), case .split = layout else {
                return nil
            }

            return CatalogSplit(id: split.id, layout: layout)
        }
    }
}
