//
//  Route.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

/// Where the lists lead. A machine and a tab are named by their ids: a path never
/// holds an object, which may be gone by the time the path is walked.
enum Route: Hashable {
    case machine(Machine.ID)

    /// A workspace's page, and a place of a machine's list whose items are put in
    /// another order.
    case workspace(Workspace.ID)
    case place(ListPlace)

    case tab(WorkspaceTab.ID)
    case terminal(WorkspaceTab.ID)

    /// The same tab's terminal once more, pushed over its page: a second surface for
    /// one tab.
    case terminalAgain(WorkspaceTab.ID)
    case phoneKey

    /// The engine's made-up scenes and terminals, each to look at.
    case scenes
}
