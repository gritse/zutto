//
//  TabStripEntry+Samples.swift
//  Zutto
//

import Foundation

nonisolated extension TabStripEntry {
    /// An entry for previews and tests: tab `number` of workspace 1, the first of
    /// several unless told otherwise.
    static func sample(
        _ number: Int = 1,
        label: String? = nil,
        signal: TabSignal? = nil,
        shortcutHint: String? = nil,
        isSelected: Bool = false,
        showsDivider: Bool = false,
        canCloseToTheRight: Bool = true,
        content: TabStripContent = .tab
    ) -> TabStripEntry {
        TabStripEntry(
            id: WorkspaceTab.ID(workspace: 1, number: number),
            label: label ?? number.formatted(),
            isFallbackLabel: label == nil,
            signal: signal,
            content: content,
            shortcutHint: shortcutHint,
            isSelected: isSelected,
            showsDivider: showsDivider,
            canCloseOthers: true,
            canCloseToTheRight: canCloseToTheRight,
            name: "",
            renamePlaceholder: label ?? number.formatted()
        )
    }
}
