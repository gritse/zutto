//
//  TabID.swift
//  HangarTests
//

@testable import HangarKit

// Short ways to name a tab in a test.

/// The id of tab `number` of workspace `workspace`.
func tabID(_ workspace: Int, _ number: Int) -> WorkspaceTab.ID {
    WorkspaceTab.ID(workspace: workspace, number: number)
}

/// The id of tab `number` of workspace 1, the workspace `Workspace.sample` makes unless
/// it is told another id.
func tabID(_ number: Int) -> WorkspaceTab.ID {
    tabID(1, number)
}
