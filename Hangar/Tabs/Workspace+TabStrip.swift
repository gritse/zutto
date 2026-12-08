//
//  Workspace+TabStrip.swift
//  Hangar
//

nonisolated extension Workspace {
    /// The workspace's tabs as its tab strip shows them, in order.
    ///
    /// - Parameters:
    ///   - isNumbered: Whether a tab without a name or a terminal title shows its
    ///     position in the strip. Otherwise it shows the directory its shell is in.
    ///   - keybindings: Which keys select a tab, to show them at the tab's trailing edge.
    func tabStripEntries(isNumbered: Bool = true, keybindings: Keybindings = Keybindings()) -> [TabStripEntry] {
        tabs.indices.map { index in
            let tab = tabs[index]
            let fallbackLabel = tab.fallbackLabel(position: index + 1, isNumbered: isNumbered, onMachine: machineNamingTabs)
            let isLast = index == tabs.count - 1
            let isSelected = tab.id == selectedTab
            let isNextSelected = !isLast && tabs[index + 1].id == selectedTab

            return TabStripEntry(
                id: tab.id,
                label: tab.label ?? fallbackLabel,
                isFallbackLabel: tab.label == nil && machineNamingTabs == nil,
                signal: tab.signal,
                shortcutHint: keybindings.stroke(forTabAt: index + 1, isLast: isLast)?.symbols,
                isSelected: isSelected,
                showsDivider: !isLast && !isSelected && !isNextSelected,
                canCloseOthers: tabs.count > 1,
                canCloseToTheRight: !isLast,
                name: tab.name ?? "",
                renamePlaceholder: tab.title ?? fallbackLabel
            )
        }
    }
}
