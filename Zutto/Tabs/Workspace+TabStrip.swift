//
//  Workspace+TabStrip.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension Workspace {
    /// The workspace's tabs as its tab strip shows them, one entry for each tab and
    /// each split, in order (`entries`).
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
            let tab = tabs[id: active] ?? WorkspaceTab(id: active)
            let fallbackLabel = tab.fallbackLabel(position: index + 1, isNumbered: isNumbered, in: labelPlace)
            let isLast = index == entries.count - 1
            let isSelected = selectedTab.map(entry.panes.contains) ?? false
            let isNextSelected = !isLast && selectedTab.map(entries[index + 1].panes.contains) == true

            return TabStripEntry(
                id: entry.id,
                label: tab.label ?? fallbackLabel,
                isFallbackLabel: tab.label == nil && tab.showsPath(in: labelPlace),
                signal: entry.panes.compactMap { tabs[id: $0]?.signal }.max(),
                content: content(of: entry, active: active, position: index + 1, isNumbered: isNumbered),
                shortcutHint: keybindings.stroke(forTabAt: index + 1, isLast: isLast)?.symbols,
                isSelected: isSelected,
                showsDivider: !isLast && !isSelected && !isNextSelected,
                canCloseOthers: entries.count > 1,
                canCloseToTheRight: !isLast,
                name: tab.name ?? "",
                renamePlaceholder: tab.title ?? fallbackLabel
            )
        }
    }

    /// What an entry's label shows: two panes each in its half, or for more the kind of
    /// the split's root.
    private func content(of entry: TabEntry, active: WorkspaceTab.ID, position: Int, isNumbered: Bool) -> TabStripContent {
        guard entry.isSplit, let split = split(of: entry.id) else {
            return .tab
        }

        guard entry.panes.count == 2 else {
            if case .split(let axis, _, _, _) = split.layout {
                return .split(axis)
            }

            return .tab
        }

        let panes = entry.panes.compactMap { id in
            tabs[id: id].map { tab in
                TabStripPane(
                    label: tab.label ?? tab.fallbackLabel(position: position, isNumbered: isNumbered, in: labelPlace),
                    isFallbackLabel: tab.label == nil && tab.showsPath(in: labelPlace),
                    signal: tab.signal,
                    isActive: tab.id == active
                )
            }
        }

        guard panes.count == 2 else {
            return .tab
        }

        return .pair(panes[0], panes[1])
    }
}
