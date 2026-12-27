//
//  WorkspacePrompts.swift
//  Zutto
//

import ZuttoEngine

/// What a workspace's row asks, whichever of its menus or swipes it was chosen from.
struct WorkspacePrompts {
    var closing: ClosingQuestion?
    var isRenaming = false
    var isChoosingIcon = false

    /// Whether its name, icon and colour are changed together.
    var isEditing = false

    /// Whether the name of a new folder is asked, which the workspace goes into.
    var isNamingFolder = false

    /// Closes the workspace, and asks first while anything runs in it.
    mutating func close(_ workspace: Workspace, in store: ZuttoStore) {
        guard let question = store.closingQuestion(for: workspace.id) else {
            return
        }

        if question.needsAsking {
            closing = question
        } else {
            store.close(question)
        }
    }
}
