//
//  Route.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

/// Where the lists lead. A machine and a tab are named by their ids: a path never
/// holds an object, which may be gone by the time the path is walked.
enum Route: Hashable {
    case machine(Machine.ID)
    case tab(WorkspaceTab.ID)
    case terminal(WorkspaceTab.ID)

    /// The same tab's terminal once more, pushed over its page: a second surface for
    /// one tab.
    case terminalAgain(WorkspaceTab.ID)
    case phoneKey
}
