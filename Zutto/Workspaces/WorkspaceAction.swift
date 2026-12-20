//
//  WorkspaceAction.swift
//  Zutto
//

import Foundation

/// What the person does to one workspace, in its row of the sidebar.
nonisolated enum WorkspaceAction: Equatable, Sendable {
    /// The person named the workspace. An empty name turns it back into an unnamed
    /// workspace, which is called after its first tab.
    case rename(String)

    /// The rename popover came up: it has the keyboard until it goes away.
    case renameBegan

    /// The rename popover went away, however the renaming ended. The keyboard goes back
    /// to the terminal of the tab in front.
    case renameEnded

    /// The person chose an icon for the workspace.
    case iconPicked(WorkspaceIconChoice)

    /// The person chose a colour for the workspace's icon, or with `nil` the sidebar's own.
    case colorPicked(WorkspaceColor?)

    /// The person gave the workspace back its default icon: the terminal, in the
    /// sidebar's own colour.
    case iconReset

    /// The person asked to close the workspace. If one of its tabs is running a process,
    /// that is confirmed first.
    case closeRequested

    /// The person dropped tabs of another workspace on the row. They move to the end of
    /// this workspace's strip, with their shells running. This workspace keeps its
    /// selected tab, and the window keeps the workspace it shows. The ids may come in
    /// any order: the tabs keep the order they had.
    case tabsDropped([WorkspaceTab.ID])

    /// The person moved a catalog's workspace into another folder of its group, by the
    /// catalog's id: it is that folder's last.
    case moveToFolder(String)

    /// The person asked for a new folder to move the workspace into: its name is asked
    /// first (`NewFolderPrompt`).
    case moveToNewFolderRequested

    /// The person took the workspace out of its folder: it is the last of its group's
    /// loose workspaces.
    case removeFromFolder

    /// What it changes of how the workspace is named or looks, for a catalog's
    /// workspace, whose look the agent keeps; `nil` for anything else.
    var catalogChange: CatalogWorkspaceChange? {
        switch self {
        case .rename(let name):
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

            return .rename(name.isEmpty ? nil : name)

        case .iconPicked(let icon):
            return .icon(icon.symbol)

        case .colorPicked(let color):
            return .color(color?.rawValue)

        case .iconReset:
            return .resetLook

        case .renameBegan, .renameEnded, .closeRequested, .tabsDropped, .moveToFolder, .moveToNewFolderRequested, .removeFromFolder:
            return nil
        }
    }
}
