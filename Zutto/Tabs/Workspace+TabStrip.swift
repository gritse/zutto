//
//  Workspace+TabStrip.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension Workspace {
    /// The workspace's tabs as its tab strip shows them, one entry for each tab and
    /// each split, in order (`entries`). An entry's label is its active pane's
    /// (`label(of:isNumbered:)`), its dot the most urgent of its panes'.
    ///
    /// - Parameters:
    ///   - isNumbered: Whether a tab without a name or a terminal title shows its
    ///     position in the strip. Otherwise it shows the directory its shell is in.
    ///   - keybindings: Which keys select an entry, to show them at its trailing edge.
    func tabStripEntries(isNumbered: Bool = true, keybindings: Keybindings = Keybindings()) -> [TabStripEntry] {
        let entries = entries

        return entries.indices.map { index in
            let entry = entries[index]
            let active = activePane(of: entry)
            let isLast = index == entries.count - 1
            let isSelected = selectedTab.map(entry.panes.contains) ?? false
            let isNextSelected = !isLast && selectedTab.map(entries[index + 1].panes.contains) == true

            return TabStripEntry(
                id: entry.id,
                label: label(of: active, isNumbered: isNumbered),
                isFallbackLabel: showsFallbackPath(of: active),
                signal: entry.panes.compactMap { tabs[id: $0]?.signal }.max(),
                content: content(of: entry, active: active, isNumbered: isNumbered),
                shortcutHint: keybindings.stroke(forTabAt: index + 1, isLast: isLast)?.symbols,
                isSelected: isSelected,
                showsDivider: !isLast && !isSelected && !isNextSelected,
                canCloseOthers: entries.count > 1,
                canCloseToTheRight: !isLast,
                name: tabs[id: active]?.name ?? "",
                renamePlaceholder: tabs[id: active]?.title ?? fallbackLabel(of: active, isNumbered: isNumbered)
            )
        }
    }

    /// What an entry's label shows: two panes each in its half, or for more the kind of
    /// the split's root and how many panes it has.
    private func content(of entry: TabEntry, active: WorkspaceTab.ID, isNumbered: Bool) -> TabStripContent {
        guard entry.isSplit, let split = split(of: entry.id) else {
            return .tab
        }

        guard entry.panes.count == 2 else {
            if case .split(let axis, _, _, _) = split.layout {
                return .split(sideBySide: axis == .horizontal, panes: entry.panes.count)
            }

            return .tab
        }

        let panes = entry.panes.map { id in
            TabStripPane(
                label: label(of: id, isNumbered: isNumbered),
                isFallbackLabel: showsFallbackPath(of: id),
                signal: tabs[id: id]?.signal,
                isActive: id == active
            )
        }

        return .pair(panes[0], panes[1])
    }
}
