//
//  Workspace.swift
//  Hangar
//

import Foundation

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    /// The default title, "Workspace N".
    var title: String

    /// The name the person gave it, if they renamed it.
    var name: String?

    var tabs: [WorkspaceTab] = []

    var selectedTab: WorkspaceTab.ID?

    /// How many tabs this workspace has created so far. New tab ids are numbered from it.
    var createdTabCount = 0

    /// What the workspace is called on screen: the person's name, or else the default title.
    var displayName: String {
        name ?? title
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

    /// The title a workspace has until the person names it.
    static func defaultTitle(for id: ID) -> String {
        String(localized: "Workspace \(id)")
    }
}
