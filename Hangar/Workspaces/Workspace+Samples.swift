//
//  Workspace+Samples.swift
//  Hangar
//

// Ready-made workspaces for previews and tests, so that neither builds them by hand.
//
// Not inside `#if DEBUG`: previews are compiled in release builds too, and one that
// used a sample would not build there.

nonisolated extension Workspace {
    /// A workspace under its default title, holding tabs with the given numbers as if
    /// they had been created in that order.
    ///
    /// - Parameters:
    ///   - id: Which workspace it is. Its tabs take their ids from it.
    ///   - numbers: The numbers of its tabs, in the order they are in the strip.
    ///   - selected: The number of the selected tab.
    static func sample(id: ID = 1, tabs numbers: [Int] = [], selected: Int? = nil) -> Workspace {
        Workspace(
            id: id,
            title: "Workspace \(id)",
            tabs: numbers.map { WorkspaceTab(id: WorkspaceTab.ID(workspace: id, number: $0)) },
            selectedTab: selected.map { WorkspaceTab.ID(workspace: id, number: $0) },
            createdTabCount: numbers.max() ?? 0
        )
    }
}
