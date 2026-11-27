//
//  Workspace.swift
//  Hangar
//

import Foundation

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    /// The N in its default title, "Workspace N". Unlike the id, a number is handed out
    /// again once no open workspace has it.
    var number: Int

    /// The name the person gave it, if they renamed it.
    var name: String?

    var tabs: [WorkspaceTab] = []

    var selectedTab: WorkspaceTab.ID?

    /// How many tabs this workspace has created so far. New tab ids are numbered from it.
    var createdTabCount = 0

    /// The title the workspace has until the person names it.
    var title: String {
        String(localized: "Workspace \(number)")
    }

    /// What the workspace is called on screen: the person's name, or else the default title.
    var displayName: String {
        name ?? title
    }

    /// Whether Claude Code is running in one of the workspace's tabs.
    var isRunningClaudeCode: Bool {
        tabs.contains(where: \.isRunningClaudeCode)
    }

    /// What the dot on the workspace's icon says: the most urgent signal among its tabs.
    /// Nil while none of them has one.
    var signal: TabSignal? {
        tabs.compactMap(\.signal).max()
    }

    /// How many of the workspace's tabs need the person. Nil when none does, so that the
    /// sidebar shows no count and not a zero.
    var needsInputCount: Int? {
        let count = tabs.count { $0.attention == .needsInput }

        return count > 0 ? count : nil
    }

    /// What the window is called while this workspace is selected.
    ///
    /// - Parameters:
    ///   - content: Whether the window is called after the workspace or after its selected
    ///     tab. Without a selected tab it is called after the workspace.
    ///   - numbersTabs: Whether a tab without a name or a terminal title shows its position
    ///     in the strip. Otherwise it shows the directory its shell is in.
    func windowTitle(_ content: WindowTitle, numbersTabs: Bool) -> String {
        guard content == .tab, let index = tabs.firstIndex(where: { $0.id == selectedTab }) else {
            return displayName
        }

        let tab = tabs[index]

        return tab.label ?? tab.fallbackLabel(position: index + 1, isNumbered: numbersTabs)
    }
}
