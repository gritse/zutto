//
//  WorkspacesState+CatalogEditing.swift
//  Hangar
//

import Foundation
import HangarRelay

// What the person changes of a catalog's workspaces and tabs that are there: a name,
// an icon, a colour, an order, a tab's workspace. Each change is asked of the agent
// and shown at once as a new tab is (`WorkspacesState+CatalogAsking`): laid over the
// catalog, and the window's workspaces made what the mirror makes of it, so that it
// shows exactly as the agent's event will. Two windows that change one thing end as
// the agent applied the changes: the last wins. A change the agent refuses has the
// window subscribe again from 0, whose snapshot settles it. Nothing is asked of an
// agent that is not `ready`: the mirror puts back what the catalog shows.

nonisolated extension WorkspacesState {
    /// Asks for a catalog's workspace to be named, or for its icon or colour to
    /// change. A `set` names only what the person changed, so that a symbol this
    /// Hangar does not know, from a newer one, is kept when the colour changes.
    mutating func askToChangeCatalogWorkspace(_ id: Workspace.ID, _ action: WorkspaceAction) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        let change: (Int) -> CatalogRequest

        switch action {
        case .rename(let name):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = trimmed.isEmpty ? nil : Self.catalogName(trimmed)

            change = { .rename(id: $0, workspace: ref.workspace, to: name) }

        case .iconPicked(let icon):
            change = { .set(id: $0, workspace: ref.workspace, icon: icon.symbol) }

        case .colorPicked(let color?):
            change = { .set(id: $0, workspace: ref.workspace, color: color.rawValue) }

        case .colorPicked(nil):
            change = { .set(id: $0, workspace: ref.workspace, clear: [Self.colorField]) }

        case .iconReset:
            change = { .set(id: $0, workspace: ref.workspace, clear: [Self.iconField, Self.colorField]) }

        case .renameEnded, .closeRequested, .tabsDropped:
            return []
        }

        return ask([change], on: machine)
    }

    /// Asks for workspaces of a catalog to be moved before another of it, or after
    /// the last with `nil`, keeping the order they had among themselves.
    mutating func askToMoveCatalogWorkspaces(_ ids: [Workspace.ID], before target: Workspace.ID?, on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard let view = catalog.machines[machine]?.view else {
            return []
        }

        let moving = ids.compactMap { workspaces[id: $0]?.catalog?.workspace }
        let anchor = target.flatMap { workspaces[id: $0]?.catalog?.workspace }
        let moves = Self.moves(of: moving, before: anchor, in: view.workspaces.map(\.id))

        let changes = moves.map { move in
            { (id: Int) in CatalogRequest.move(id: id, workspace: move.id, to: move.index) }
        }

        return ask(changes, on: machine)
    }

    /// Asks for what the person asked of a catalog's tabs, which the tabs' reducer
    /// handed back: a new tab, a tab's name, or a new order of the strip.
    mutating func askForCatalogTabChange(_ change: CatalogTabChange, in id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        switch change {
        case .newTab(let directory):
            return askForCatalogTab(in: id, directory: directory)

        case .rename(let tab, let name):
            guard let session = catalogSession(of: tab) else {
                return []
            }

            let name = name.map(Self.catalogName)

            return ask([{ .rename(id: $0, workspace: ref.workspace, session: session, to: name) }], on: machine)

        case .move(let ids, let target):
            guard let view = catalog.machines[machine]?.view else {
                return []
            }

            let moving = ids.compactMap { catalogSession(of: $0) }
            let anchor = target.flatMap { catalogSession(of: $0) }
            let moves = Self.moves(of: moving, before: anchor, in: view.sessions(in: ref.workspace).map(\.id))

            let changes = moves.map { move in
                { (id: Int) in CatalogRequest.move(id: id, workspace: ref.workspace, session: move.id, to: move.index) }
            }

            return ask(changes, on: machine)
        }
    }

    /// Asks for tabs of a catalog's workspaces to move to the end of another of the
    /// same catalog, from workspace to workspace in the order of the sidebar, and in
    /// the order of the strip within each. The mirror moves them with their sessions,
    /// under new ids. A tab of another machine, or of none, stays where it is.
    ///
    /// - Returns: The effects, and the workspaces the tabs were taken from.
    mutating func askToMoveCatalogTabs(_ ids: [WorkspaceTab.ID], to target: Workspace.ID) -> (effects: [WorkspacesEffect], sources: [Workspace.ID]) {
        guard let destination = workspaces[id: target], let ref = destination.catalog, let machine = catalogMachine(of: destination) else {
            return ([], [])
        }

        guard let view = catalog.machines[machine]?.view else {
            return ([], [])
        }

        let picked = Set(ids)
        let sources = workspaces.filter { $0.id != target && $0.catalog != nil && catalogMachine(of: $0) == machine }
        var moving: [String] = []
        var taken: [Workspace.ID] = []

        for source in sources {
            let sessions = source.tabs.filter { picked.contains($0.id) }.compactMap { $0.relay?.session?.name }

            if !sessions.isEmpty {
                moving += sessions
                taken.append(source.id)
            }
        }

        let end = view.sessions(in: ref.workspace).count

        let changes = moving.enumerated().map { place, session in
            { (id: Int) in CatalogRequest.move(id: id, workspace: ref.workspace, session: session, to: end + place) }
        }

        return (ask(changes, on: machine), taken)
    }

    /// Asks for changes, in order, shows them and returns the effects that send them.
    private mutating func ask(_ changes: [(Int) -> CatalogRequest], on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard var known = catalog.machines[machine], known.phase == .ready else {
            return mirrorCatalog(of: machine)
        }

        let requests = changes.map { known.ask($0) }

        catalog.machines[machine] = known

        return requests.map { .catalog(.send(machine, $0)) } + mirrorCatalog(of: machine)
    }

    /// The catalog's id of a tab's session.
    private func catalogSession(of tab: WorkspaceTab.ID) -> String? {
        workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.session?.name
    }

    /// The `move`s that put ids before an anchor, or at the end with `nil`, keeping
    /// the order they have, as `Array.move(ids:before:)` does: each is taken out and
    /// put before the anchor, at its place once the ones before it moved. An anchor
    /// that moves itself is the end.
    static func moves(of moving: [String], before anchor: String?, in order: [String]) -> [(id: String, index: Int)] {
        let picked = Set(moving)
        let anchor = anchor.flatMap { picked.contains($0) ? nil : $0 }
        var order = order
        var moves: [(id: String, index: Int)] = []

        for id in order where picked.contains(id) {
            order.removeAll { $0 == id }

            let index = anchor.flatMap { order.firstIndex(of: $0) } ?? order.count

            order.insert(id, at: index)
            moves.append((id, index))
        }

        return moves
    }

    /// A name as the agent takes it: at most `CatalogLimits.textBytes` bytes, cut
    /// between characters. A longer one would be refused.
    static func catalogName(_ name: String) -> String {
        var bytes = 0
        var kept = ""

        for character in name {
            bytes += character.utf8.count

            guard bytes <= CatalogLimits.textBytes else {
                break
            }

            kept.append(character)
        }

        return kept
    }

    /// The fields of a workspace's look that `set` puts back to none.
    private static let iconField = "icon"
    private static let colorField = "color"
}
