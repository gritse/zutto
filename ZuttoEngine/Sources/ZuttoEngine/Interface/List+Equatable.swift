//
//  List+Equatable.swift
//  ZuttoEngine
//

// A folder, a workspace and a tab are `Equatable`, by being the same object, as a machine is, for
// `.animation(_:value:)` and `.onChange(of:)`. They are not `Hashable`: a navigation path takes ids.

extension WorkspaceFolder: Equatable {
    public nonisolated static func == (one: WorkspaceFolder, other: WorkspaceFolder) -> Bool {
        one === other
    }
}

extension Workspace: Equatable {
    public nonisolated static func == (one: Workspace, other: Workspace) -> Bool {
        one === other
    }
}

extension WorkspaceTab: Equatable {
    public nonisolated static func == (one: WorkspaceTab, other: WorkspaceTab) -> Bool {
        one === other
    }
}
