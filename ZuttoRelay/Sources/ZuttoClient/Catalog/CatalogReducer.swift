//
//  CatalogReducer.swift
//  Zutto
//

import ZuttoProtocol

/// Applies an action to what the window knows of the machines' catalogs, and returns
/// the side effects it calls for, with what the window does about its workspaces in
/// the same pass (`CatalogChanges`). This is the only place that part of the state
/// changes.
///
/// A snapshot replaces a machine's mirror, whatever it had; an event is followed
/// (`Catalog.follow`), and one that does not follow, a revision with a gap or a change
/// to what the mirror does not have, has the window subscribe again from 0, once,
/// and follow nothing until the snapshot comes. A refused change does the same: the
/// snapshot settles what the window showed of it. On every connection the window
/// subscribes from the revision it has and asks again, with their ids, the changes
/// that were not answered: the one list of them is the state's.
///
/// What the agent tells beside the catalog, what programs report, the titles and
/// what runs in the sessions, is kept beside the mirror (`takeReports`).
@discardableResult
public nonisolated func catalogReduce(catalog: inout CatalogState, action: CatalogAction) -> CatalogChanges {
    var changes = reduce(catalog: &catalog, action: action)

    // Whatever came of it is of that machine's catalog.
    changes.machine = action.machine

    return changes
}

private nonisolated func reduce(catalog: inout CatalogState, action: CatalogAction) -> CatalogChanges {
    var changes = CatalogChanges()

    // A machine the app left takes no action but the return. Whatever else arrives
    // is of the connection that was let go or of a wait that was dropped, and nothing
    // of it may connect, ask or wait while the app is away.
    if catalog.machines[action.machine]?.isLeft == true, action != .returned(action.machine) {
        return changes
    }

    switch action {
    case .retry(let machine):
        guard let known = catalog.machines[machine] else {
            return changes
        }

        let phase = known.phase

        // A machine in the list that is connected is connected to anew: its program may be
        // another by now, which takes the sessions over once it is asked. Its tabs have
        // connections of their own. This Mac's agent says by itself that it hands over.
        // One whose connection is suspected to be dead, whether it is still looked at or
        // being proven, is not waited for either: its handler, as it is stopped, has that
        // connection replaced (`CatalogHandler.stop`).
        let isMadeAnew = (phase == .ready || known.way == .suspected) && machine != .thisMac

        guard isMadeAnew || phase.trouble != nil else {
            return changes
        }

        catalog.machines[machine]?.forgetRetries()
        catalog.machines[machine]?.phase = .connecting
        catalog.machines[machine]?.subscription = nil
        catalog.machines[machine]?.awaitsSnapshot = false
        catalog.machines[machine]?.way = nil
        changes.effects = (isMadeAnew ? [.disconnect(machine)] : []) + [.connect(machine)]
        changes.retried = true

    // Tried while it stays `reconnecting`, as the person sees it, until the try says.
    case .retryDue(let machine):
        guard case .reconnecting = catalog.machines[machine]?.phase else {
            return changes
        }

        changes.effects = [.connect(machine)]

    // A wake tries at once what waits, and the waits grow again from the first for
    // one being tried too. They stay short for a while where the app says so.
    case .woke(let machine):
        switch catalog.machines[machine]?.phase {
        case .reconnecting:
            catalog.machines[machine]?.retries = 0
            catalog.machines[machine]?.quickTries = catalog.quickTriesAfterWake
            changes.effects = [.connect(machine)]

        case .connecting:
            catalog.machines[machine]?.retries = 0
            catalog.machines[machine]?.quickTries = catalog.quickTriesAfterWake

        // Its connection may turn out not to have survived.
        case .ready:
            catalog.machines[machine]?.quickTries = catalog.quickTriesAfterWake

        case .unreachable, nil:
            break
        }

    // The phase stays: its agent said nothing yet, and may answer the next moment.
    case .suspected(let machine):
        guard machine != .thisMac, catalog.machines[machine] != nil else {
            return changes
        }

        catalog.machines[machine]?.way = .suspected
        changes.suspected = machine

    case .reached(let machine, let isSameConnection):
        guard machine != .thisMac, catalog.machines[machine] != nil else {
            return changes
        }

        // Of a machine that is `ready`, whose agent answers, its phase says it. Nor has it
        // a network to wait for any more.
        if catalog.machines[machine]?.phase == .ready {
            catalog.machines[machine]?.way = nil
            catalog.machines[machine]?.quickTries = 0
        } else {
            catalog.machines[machine]?.way = .open
        }

        if isSameConnection {
            changes.wasThere = machine
        } else {
            changes.reached = machine
        }

    case .stayedConnected(let machine):
        catalog.machines[machine]?.forgetRetries()

    case .connected(let machine, let seed, let build, let greeting):
        guard var known = catalog.machines[machine] else {
            return changes
        }

        known.seed = known.seed ?? seed
        known.build = build
        known.greeting = greeting

        // Who shows what may have changed while nobody told.
        known.windows = [:]
        known.quickTries = 0

        // It answers over whatever connection was made or proven.
        if known.way == .suspected {
            known.way = nil
        }

        // A mirror that was shown stays while the window subscribes again, after a
        // hand-over: the holders run on.
        if known.mirror == nil {
            known.phase = .connecting
        }

        // The sessions from before an update are another agent's to say: what the
        // person said yes to may not be what it would restart.
        known.pending = known.pending.filter { !MachineCatalog.renews($0.value) }

        let subscribe = known.subscribe(since: known.mirror?.revision ?? 0)
        let unanswered = known.pending.keys.sorted().compactMap { known.pending[$0] }
        let listing = known.claudeListing.map { [CatalogRequest.claudeSessions(id: $0)] } ?? []

        catalog.machines[machine] = known
        changes.effects = ([subscribe] + unanswered + listing).map { .send(machine, $0) }

    case .told(let machine, let event):
        guard var known = catalog.machines[machine] else {
            return changes
        }

        let isSnapshot = event.event == CatalogEvent.snapshotWord

        // Before the snapshot asked for there is nothing to follow.
        guard isSnapshot || (known.mirror != nil && !known.awaitsSnapshot) else {
            return changes
        }

        let before = known.view
        var mirror = known.mirror ?? Catalog(id: "")

        guard mirror.follow(event) else {
            let subscribe = known.subscribe(since: 0)

            catalog.machines[machine] = known
            changes.effects = [.send(machine, subscribe)]

            return changes
        }

        known.mirror = mirror
        known.awaitsSnapshot = known.awaitsSnapshot && !isSnapshot

        if takeReports(of: event, into: &known) {
            changes.reported = machine
            changes.reportedQuietly = isSnapshot || known.subscription != nil
        }

        // Acted on as it is told, and never by what was kept (`MachineCatalog.windows`): a tab
        // another Zutto took is freed by the event that says no window shows its
        // session, and a tab that waits for its machine yields to the one that says
        // another's does. A value kept from before could be about this window's own
        // connection, which the holder had not seen go yet; missing an event
        // instead only leaves a tab as it was before this, waiting for its Take
        // Back or attaching again, which is the safe side.
        let windows = event.windows ?? [:]

        changes.unshown = windows.filter { $0.value.isEmpty }.map(\.key).sorted()
        changes.shownElsewhere = windows.filter { !$0.value.isEmpty && $0.value != catalog.zutto }.map(\.key).sorted()

        catalog.machines[machine] = known
        changes.changed = changed(machine, from: before, to: known.view)

    case .replied(let machine, let reply):
        guard catalog.machines[machine] != nil, let id = reply.id else {
            return changes
        }

        changes = answer(reply, to: id, on: machine, in: &catalog)

    case .unreachable(let machine, let trouble):
        guard var known = catalog.machines[machine] else {
            return changes
        }

        let before = known.view

        let retry = known.planRetry(after: trouble, on: machine, longest: catalog.longestWait)

        // Tried again by itself, it asks again what was not answered, with the same
        // ids, but only for about two minutes of tries, however long the app's waits
        // grow (`CatalogRetry.askedAgainFor`): after a longer while what was asked is
        // no longer what the person wants, and the snapshot settles it. Otherwise it
        // is given up at once.
        if retry?.givesUpWhatWasAsked != false {
            giveUpWhatWasAsked(of: &known, into: &changes)
        }

        if let retry {
            known.phase = .reconnecting(trouble)
            changes.effects = [.retryLater(machine, after: retry.wait)]
        } else {
            known.phase = .unreachable(trouble)
        }

        // What the trouble says of the machine goes for the connection too, but for the
        // silence that was suspected: the connection is as much in doubt until the next
        // try.
        if known.way != .suspected || trouble != .noReply {
            known.way = nil
        }

        known.subscription = nil
        known.awaitsSnapshot = false
        catalog.machines[machine] = known
        changes.changed = changed(machine, from: before, to: known.view)

        // Whether its tabs can be reached tells another machine's what to do; an end
        // that leaves it open changes nothing for them.
        if machine != .thisMac, trouble.saysTheMachineIsNotReached {
            changes.notReached = machine
        } else if machine != .thisMac, trouble.saysTheMachineIsReached {
            changes.reached = machine
        }

    // The machine is `connecting` again, whatever it was but for one that waits for
    // the person, and keeps what it showed: the mirror and what the agent told
    // beside it stay, and the return subscribes from its revision. What was asked is
    // given up as for a machine that is not tried again by itself: nobody knows how
    // long the app is away, and after a while it is no longer what the person wants.
    case .left(let machine):
        guard var known = catalog.machines[machine] else {
            return changes
        }

        changes.effects = [.disconnect(machine)]

        // A machine whose way waits for the person is not left: it stays as it is,
        // so that the return, which is no try of the person's, does not try it. Its
        // handler goes all the same, and the person's try makes one anew.
        if case .unreachable(.needsThePerson) = known.phase {
            return changes
        }

        let before = known.view

        giveUpWhatWasAsked(of: &known, into: &changes)

        known.forgetRetries()
        known.phase = .connecting
        known.way = nil
        known.subscription = nil
        known.awaitsSnapshot = false
        known.isLeft = true
        catalog.machines[machine] = known
        changes.changed = changed(machine, from: before, to: known.view)

    // Only a machine that was left: one that was not is as the app has it, and so
    // is one that waits for the person, which `left` leaves as it is.
    case .returned(let machine):
        guard catalog.machines[machine]?.isLeft == true else {
            return changes
        }

        catalog.machines[machine]?.isLeft = false
        changes.effects = [.connect(machine)]
    }

    return changes
}

/// Gives up what was asked of a machine's agent and not answered: the sessions whose
/// start was among it are refused, and an import that waits for its list is told that
/// none comes.
private nonisolated func giveUpWhatWasAsked(of known: inout MachineCatalog, into changes: inout CatalogChanges) {
    changes.refused = known.pending.keys.sorted().compactMap { known.pending[$0] }.filter(isStart).compactMap(\.session)
    known.pending = [:]

    if known.claudeListing != nil {
        known.claudeListing = nil
        changes.claudeSessions = .notReached
    }
}

/// Takes what the agent tells beside the catalog: a snapshot's statuses and titles
/// replace what was kept, a `status` event changes the sessions it names, a `facts`
/// event replaces what runs in the sessions it names, and a session that closed is
/// forgotten. Whether anything changed.
private nonisolated func takeReports(of event: CatalogEvent, into known: inout MachineCatalog) -> Bool {
    let before = (known.statuses, known.titles, known.facts)

    switch event.event {
    case CatalogEvent.snapshotWord:
        let sessions = Set((event.sessions ?? []).map(\.id))

        known.statuses = event.statuses ?? [:]
        known.titles = event.titles ?? [:]
        known.windows = (event.windows ?? [:]).filter { !$0.value.isEmpty }
        known.facts = known.facts.filter { sessions.contains($0.key) }
        known.mark = event.mark

    case CatalogEvent.statusWord:
        known.mark = event.mark

        for (session, records) in event.statuses ?? [:] {
            known.statuses[session] = records.isEmpty ? nil : records
        }

        for (session, title) in event.titles ?? [:] {
            known.titles[session] = title.isEmpty ? nil : title
        }

        for (session, zutto) in event.windows ?? [:] {
            known.windows[session] = zutto.isEmpty ? nil : zutto
        }

    case CatalogEvent.factsWord:
        for (session, facts) in event.facts ?? [:] {
            known.facts[session] = facts == CatalogFacts() ? nil : facts
        }

    case CatalogEvent.sessionClosedWord:
        guard let session = event.session?.id else {
            return false
        }

        known.statuses[session] = nil
        known.titles[session] = nil
        known.facts[session] = nil
        known.windows[session] = nil

    default:
        return false
    }

    return before.0 != known.statuses || before.1 != known.titles || before.2 != known.facts
}

/// Begins to mirror a machine's catalog, the first time the window asks: its
/// workspaces come from it from then on, for the life of the window.
public nonisolated func beginCatalog(of machine: CatalogMachine, in catalog: inout CatalogState) -> [CatalogEffect] {
    guard catalog.machines[machine] == nil else {
        return []
    }

    catalog.machines[machine] = MachineCatalog()

    return [.connect(machine)]
}

/// What a reply means: the subscription's makes the machine `ready`, a change's
/// takes it off the list, and a refused one subscribes again from 0.
private nonisolated func answer(_ reply: CatalogReply, to id: Int, on machine: CatalogMachine, in catalog: inout CatalogState) -> CatalogChanges {
    var changes = CatalogChanges()

    guard var known = catalog.machines[machine] else {
        return changes
    }

    let isDone = reply.status == SessionExitStatus.done

    if id == known.subscription {
        known.subscription = nil

        if isDone, known.phase != .ready {
            known.phase = .ready
            known.way = nil
            known.firstWorkspaceDue = true
            changes.turnedReady = machine
            changes.reached = machine == .thisMac ? nil : machine
        }

        catalog.machines[machine] = known

        return changes
    }

    if id == known.claudeListing {
        known.claudeListing = nil
        catalog.machines[machine] = known
        changes.claudeSessions = isDone ? .listed(reply.claudeSessions ?? []) : .refused(status: reply.status)

        return changes
    }

    let before = known.view

    guard let request = known.pending.removeValue(forKey: id) else {
        return changes
    }

    let starts = isStart(request) ? request.session.map { [$0] } ?? [] : []

    if isDone {
        known.refusal = nil
        changes.started = starts
    } else {
        known.refusal = MachineCatalog.words(refusing: reply)
        changes.refused = starts
        changes.effects = [.send(machine, known.subscribe(since: 0))]

        // An imported session that was refused, as one resumes it already, leaves
        // no empty workspace behind.
        if request.claude != nil, let workspace = request.workspace {
            changes.effects.append(.send(machine, known.ask { .close(id: $0, workspace: workspace, onlyIfEmpty: true) }))
        }
    }

    catalog.machines[machine] = known
    changes.changed = changed(machine, from: before, to: known.view)

    return changes
}

/// Whether a request has a holder started.
private nonisolated func isStart(_ request: CatalogRequest) -> Bool {
    request.session != nil && (request.ask == CatalogRequest.createWord || request.ask == CatalogRequest.restartWord)
}

/// The machine, when what the window shows of its catalog changed: its workspaces and
/// folders, its sessions or its splits, not only the revision.
private nonisolated func changed(_ machine: CatalogMachine, from before: Catalog?, to after: Catalog?) -> CatalogMachine? {
    guard before?.items != after?.items || before?.sessions != after?.sessions || before?.splits != after?.splits
        || (before == nil) != (after == nil) else {
        return nil
    }

    return machine
}
