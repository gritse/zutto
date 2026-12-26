//
//  ListShown.swift
//  ZuttoEngine
//

internal import Foundation

/// What a machine's list shows, as plain values by id: everything the objects of its
/// folders, workspaces and tabs say. It is made from what the machine's agent told
/// (`ListShown+Catalog.swift`), compared with the one before, and what differs is
/// written into the objects.
nonisolated struct ListShown: Equatable, Sendable {
    /// Which catalog the machine's agent keeps, by its id: a machine that is listed
    /// twice shows one catalog under two names.
    var catalog = ""

    /// What is at the top level, in the Mac's order.
    var items: [ListItem.ID] = []

    /// Every workspace, folders opened out, in the list's order.
    var workspaces: [Workspace.ID] = []

    var folders: [WorkspaceFolder.ID: FolderShown] = [:]
    var shownWorkspaces: [Workspace.ID: WorkspaceShown] = [:]
    var tabs: [WorkspaceTab.ID: TabShown] = [:]

    /// The tabs, in the list's order.
    var order: [WorkspaceTab.ID] = []

    /// Those of them that are news, in the list's order, each with its signal: made
    /// with the list, so that the store's sums cost nothing for a machine of which
    /// nothing changed.
    var news: [TabNews] = []

    /// The sums over all of it.
    var counts = TabCounts(tabs: 0)
}

nonisolated extension ListShown {
    /// This list as it is shown while the lists are held: what the list before
    /// had, in the order and the places it had it, each thing saying what it says
    /// now. Nothing comes, goes or moves, a tab says the workspace it was in, and
    /// what went says what it said last. The sums are those of now.
    func holding(_ old: ListShown) -> ListShown {
        var held = old

        held.catalog = catalog
        held.counts = counts
        held.news = news

        for (id, was) in old.tabs {
            guard var now = tabs[id] else {
                continue
            }

            now.workspace = was.workspace
            held.tabs[id] = now
        }

        for (id, was) in old.shownWorkspaces {
            guard var now = shownWorkspaces[id] else {
                continue
            }

            now.tabs = was.tabs
            held.shownWorkspaces[id] = now
        }

        for (id, was) in old.folders {
            guard var now = folders[id] else {
                continue
            }

            now.items = was.items
            held.folders[id] = now
        }

        return held
    }
}

/// A tab that is news, and how urgent.
nonisolated struct TabNews: Equatable, Sendable {
    let tab: WorkspaceTab.ID
    let signal: TabSignal
}

/// What a folder shows.
nonisolated struct FolderShown: Equatable, Sendable {
    var name: String
    var items: [ListItem.ID]
    var signal: TabSignal?
    var counts: TabCounts

    /// Its machine's.
    var takesChanges = false
}

/// What a workspace shows.
nonisolated struct WorkspaceShown: Equatable, Sendable {
    var label: String
    var name: String?
    var icon: String?
    var color: WorkspaceColor?
    var tabs: [WorkspaceTab.ID]
    var signal: TabSignal?
    var counts: TabCounts
    var runsClaudeCode: Bool

    /// Its machine's.
    var takesChanges = false
}

/// What a tab shows.
nonisolated struct TabShown: Equatable, Sendable {
    var workspace: Workspace.ID
    var label: String
    var name: String?
    var directory: String?
    var signal: TabSignal?
    var signalSince: Date?
    var runsClaudeCode: Bool
    var phase: WorkspaceTab.Phase
    var running: WorkspaceTab.Running

    /// Its machine's.
    var takesChanges = false
}
