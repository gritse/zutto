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
    ///   - claudeCode: The numbers of the tabs that have Claude Code running in them.
    static func sample(
        id: ID = 1,
        tabs numbers: [Int] = [],
        selected: Int? = nil,
        claudeCode: Set<Int> = []
    ) -> Workspace {
        Workspace(
            id: id,
            number: id,
            name: nil,
            tabs: numbers.map { number in
                WorkspaceTab(
                    id: WorkspaceTab.ID(workspace: id, number: number),
                    status: claudeCode.contains(number) ? .claudeCode() : nil
                )
            },
            selectedTab: selected.map { WorkspaceTab.ID(workspace: id, number: $0) },
            createdTabCount: numbers.max() ?? 0
        )
    }

    /// A workspace under its default title, with one tab running Claude Code for each
    /// of `signals`, in that order. Its first tab is the selected one.
    static func sample(id: ID = 1, showing signals: [TabSignal]) -> Workspace {
        Workspace(
            id: id,
            number: id,
            tabs: signals.enumerated().map { index, signal in
                WorkspaceTab.sample(id: WorkspaceTab.ID(workspace: id, number: index + 1), showing: signal)
            },
            selectedTab: signals.isEmpty ? nil : WorkspaceTab.ID(workspace: id, number: 1),
            createdTabCount: signals.count
        )
    }
}
