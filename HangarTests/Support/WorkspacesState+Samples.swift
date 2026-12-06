//
//  WorkspacesState+Samples.swift
//  HangarTests
//

@testable import HangarKit

// A ready-made window state for tests. The workspaces in it come from `Workspace.sample`,
// which lives beside the model because previews use it too.

extension WorkspacesState {
    /// A state holding workspaces with the given ids, as if they had been created in
    /// that order. They have no tabs, unless a test adds some.
    static func sample(ids: [Int], selection: Int?) -> WorkspacesState {
        WorkspacesState(
            workspaces: ids.map { .sample(id: $0) },
            selection: selection,
            createdCount: ids.max() ?? 0
        )
    }
}
