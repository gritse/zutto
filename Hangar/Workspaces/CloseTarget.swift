//
//  CloseTarget.swift
//  Hangar
//

/// Something a person can ask to close, together with whatever is running in it.
nonisolated enum CloseTarget: Equatable, Sendable {
    case tab(WorkspaceTab.ID)
    case workspace(Workspace.ID)
    case window
}
