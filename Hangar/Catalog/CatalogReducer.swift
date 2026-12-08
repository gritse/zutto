//
//  CatalogReducer.swift
//  Hangar
//

import HangarRelay

/// Applies an action to what the window knows of the machines' catalogs, and returns
/// the side effects it calls for. This is the only place that part of the state
/// changes.
///
/// A snapshot replaces a machine's mirror, whatever it had; an event is followed
/// (`Catalog.follow`), and one that does not follow, a revision with a gap or a change
/// to what the mirror does not have, has the window subscribe again from 0, which
/// brings a snapshot. A refused change does the same: the snapshot settles what the
/// window showed of it.
///
/// What the window shows of a catalog is its workspaces, which are the window's: the
/// reducer hands back what the window does about them in the same pass.
///
/// - Returns: The effects; the machine whose catalog the window shows changed, for
///   the window to mirror it into its workspaces; the sessions whose holder was
///   started at the window's request, to attach their tabs to; and those whose start
///   was refused.
@discardableResult
nonisolated func catalogReduce(
    catalog: inout CatalogState,
    action: CatalogAction
) -> (effects: [CatalogEffect], changed: CatalogMachine?, started: [String], refused: [String]) {
    switch action {
    case .begin(let machine):
        guard catalog.machines[machine] == nil else {
            return ([], nil, [], [])
        }

        catalog.machines[machine] = MachineCatalog()

        return ([.connect(machine)], nil, [], [])

    case .retry(let machine):
        guard case .unreachable = catalog.machines[machine]?.phase else {
            return ([], nil, [], [])
        }

        catalog.machines[machine]?.phase = .connecting

        return ([.connect(machine)], nil, [], [])

    case .connected(let machine, let seed, let build):
        guard var known = catalog.machines[machine] else {
            return ([], nil, [], [])
        }

        known.seed = known.seed ?? seed
        known.build = build

        // A mirror that was shown stays while the window subscribes again, after a
        // hand-over: the holders run on.
        if known.mirror == nil {
            known.phase = .connecting
        }

        let request = known.subscribe(since: known.mirror?.revision ?? 0)

        catalog.machines[machine] = known

        return ([.send(machine, request)], nil, [], [])

    case .told(let machine, let event):
        guard var known = catalog.machines[machine] else {
            return ([], nil, [], [])
        }

        // Before the first snapshot there is nothing to follow.
        guard known.mirror != nil || event.event == CatalogEvent.snapshotWord else {
            return ([], nil, [], [])
        }

        let before = known.view
        var mirror = known.mirror ?? Catalog(id: "")

        guard mirror.follow(event) else {
            let request = known.subscribe(since: 0)

            catalog.machines[machine] = known

            return ([.send(machine, request)], nil, [], [])
        }

        known.mirror = mirror
        known.phase = .ready
        catalog.machines[machine] = known

        return ([], changed(machine, from: before, to: known.view), [], [])

    case .replied(let machine, let reply):
        guard var known = catalog.machines[machine], let id = reply.id else {
            return ([], nil, [], [])
        }

        if id == known.subscription {
            known.subscription = nil
            catalog.machines[machine] = known

            return ([], nil, [], [])
        }

        let before = known.view

        guard let request = known.pending.removeValue(forKey: id) else {
            return ([], nil, [], [])
        }

        let starts = isStart(request) ? request.session.map { [$0] } ?? [] : []

        guard reply.status == SessionExitStatus.done else {
            let subscribe = known.subscribe(since: 0)

            catalog.machines[machine] = known

            return ([.send(machine, subscribe)], changed(machine, from: before, to: known.view), [], starts)
        }

        catalog.machines[machine] = known

        return ([], changed(machine, from: before, to: known.view), starts, [])

    case .unreachable(let machine, let message):
        guard var known = catalog.machines[machine] else {
            return ([], nil, [], [])
        }

        let before = known.view
        let starts = known.pending.values.filter(isStart).compactMap(\.session)

        known.phase = .unreachable(message)
        known.pending = [:]
        known.subscription = nil
        catalog.machines[machine] = known

        return ([], changed(machine, from: before, to: known.view), [], starts)
    }
}

/// Whether a request has a holder started.
private nonisolated func isStart(_ request: CatalogRequest) -> Bool {
    request.session != nil && (request.ask == CatalogRequest.createWord || request.ask == CatalogRequest.restartWord)
}

/// The machine, when what the window shows of its catalog changed: its workspaces or
/// its sessions, not only the revision.
private nonisolated func changed(_ machine: CatalogMachine, from before: Catalog?, to after: Catalog?) -> CatalogMachine? {
    guard before?.workspaces != after?.workspaces || before?.sessions != after?.sessions || (before == nil) != (after == nil) else {
        return nil
    }

    return machine
}
