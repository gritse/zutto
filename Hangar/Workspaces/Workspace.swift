//
//  Workspace.swift
//  Hangar
//

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    var title: String

    var tabs: [WorkspaceTab] = []

    var selectedTab: WorkspaceTab.ID?

    /// How many tabs this workspace has created so far. New tab ids are numbered from it.
    var createdTabCount = 0

    /// The selected tab's position in the strip, counting from 1.
    var selectedTabNumber: Int? {
        guard let index = tabs.firstIndex(where: { $0.id == selectedTab }) else {
            return nil
        }

        return index + 1
    }
}
