//
//  MobileReducer.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// Applies an action to what the engine knows. Each part has a reducer of its own, and
/// what one part's change means for the others is decided here: a machine that came
/// gets a connection and has its agent followed, one that went has both ended, a
/// host key the person trusted is kept, and a key of this phone's lets the machines
/// that waited for it go on. So is what the app being there or away means for the
/// connections and for the agents.
///
/// The engine asks for no connection itself. `connectionsReduce` says which machines
/// may be asked now, and on whose word, and each is asked by whoever follows its
/// agent, which the shared library's part of the state is told (`ask`).
nonisolated func mobileReduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
    let holds = state.connections.holds
    let taker = state.inputTaker
    var effects = reduce(state: &state, action: action)

    // Whatever the action was, it may have been the last step to a connection.
    effects += state.saveWhatConnected()

    // Whatever the action was, it may have settled what the person asked of a
    // machine's agent: a request that was given up has no answer to say so. What
    // failed is shown, unless a notice of what failed before is still up.
    effects += state.settleChanges()
    state.changes.showWhatFailed()

    // The tab a notification led to is in its machine's list by now, or is not.
    state.followExpectedTab()

    // After everything that can leave the open tab waiting, it is shown: one that
    // can attach does.
    effects += state.followOpenTab()

    // Then it is known which tab is on the screen, and how long the person looks at it.
    effects += state.push.client.show(state.watched).map(MobileEffect.push)

    // Whatever the action was, a machine may have come, gone, or be reached otherwise.
    effects += state.followPush()

    // And with it whether the app is in front, and what is on its screen.
    effects += state.followClient()

    // Which attach takes what is typed follows from the whole state: the tab, the
    // app being there, and its machine's link.
    if state.inputTaker != taker {
        effects.append(.tab(.takeInput(attach: state.inputTaker)))
    }

    // Until when a machine is held back is told to its connection before anything
    // else of the same pass, so that what is asked next is held to it.
    return state.connections.holdEffects(since: holds).map(MobileEffect.connections) + effects
}

/// The reducer itself, without what tells the connections of their holds.
private nonisolated func reduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
    switch action {
    case .launched:
        return state.machines.reading().map(MobileEffect.machines) + state.push.read().map(MobileEffect.push)

    case .becameActive(let now):
        let reading = state.machines.readingAgain().map(MobileEffect.machines)
            + (state.push.arrive() + state.push.client.arrive()).map(MobileEffect.push)

        // A screen that held the lists and was not told how its drag ended holds
        // them no longer: a drag that still goes on says so at its next update.
        state.holdsLists = false

        // Active again after it only was inactive: nothing was left, so nothing
        // returns.
        guard state.presence != .there else {
            return reading
        }

        state.presence = .there

        // The connections' owner is told that the app is there before anything is
        // asked for, and each agent that the app is back before it connects.
        return reading + state.take(state.connections.arrive(at: now, machines: state.machines))

    case .resignedActive:
        state.push.client.isInFront = false

        return []

    // In this order: the system is asked for time; the agents hear that the app is not in
    // front, unless they did as it was no more active; the connections' owner is told, so
    // that nothing is made from now on; the open tab's session is told `close`, so
    // that other Zuttos see it free; the agents are let go of, each with a word
    // that it reads before its connection ends; and then the links are closed, each
    // once what was sent on it has left. The time is given back once the links are
    // closed and the machines said how the programs of the attaches that were let
    // go of ended, or did not in their time: what is in doubt is known by then.
    case .enteredBackground:
        guard state.presence == .there else {
            return []
        }

        state.push.client.isInFront = false

        let left = state.followClient()

        state.presence = .away
        state.timeHeldFor = .links
        state.holdsLists = false
        state.connections.leave()
        state.push.leave()

        let leaving = state.tab.open.map { state.tab.leave(state.facts(of: $0.id)) } ?? []

        return [.presence(.holdBackgroundTime)]
            + left
            + [.connections(.away)]
            + leaving.map(MobileEffect.tab)
            + state.leaveAgents()
            + [.connections(.closeLinks)]
            + state.machines.saved.flatMap { state.saveList(of: $0.id) }

    // Each link is reset before the time is given back, as the app may be halted
    // right behind that (`PhoneConnections.closeLinksNow`).
    case .backgroundTimeEnds:
        state.timeHeldFor = .nothing

        return [.connections(.closeLinksNow), .presence(.giveBackBackgroundTime)]

    case .networkChanged(let now):
        guard state.presence == .there else {
            return []
        }

        state.push.tryAgainNow()

        return state.take(state.connections.followNetwork(at: now, machines: state.machines)) + [.presence(.tellOfTheNetwork)]

    case .machines(let action):
        let (effects, changes) = machinesReduce(machines: &state.machines, action: action)
        let followed = effects.map(MobileEffect.machines) + state.follow(changes)

        switch action {
        case .filesRead:
            return followed + state.readSavedLists()

        // Reached otherwise, it may be another machine, whose list is another too.
        case .change, .remove:
            return followed + (changes.gone + changes.toConnect + changes.otherSystem).flatMap { state.forgetSavedList(of: $0) }

        default:
            return followed
        }

    case .savedListsRead(let lists):
        state.take(lists)

        return []

    case .connections(let action):
        return reduceConnections(state: &state, action: action)

    case .catalog(let action):
        // An answer about this phone's messages is nobody else's business.
        if case .replied(let machine, let reply) = action, let id = reply.id, CatalogOwnID.isAboutPush(id) {
            return state.takePushReply(reply, of: machine)
        }

        if case .replied(let machine, let reply) = action, reply.id == CatalogOwnID.pushLog {
            state.takeLogReply(reply, of: machine)

            return []
        }

        if case .replied(let machine, let reply) = action, reply.id == CatalogOwnID.client {
            state.takeClientReply(reply, of: machine)

            return []
        }

        guard var catalog = state.catalog else {
            return []
        }

        // The agent's follower says that the way to the machine waits for the person,
        // and the connection keeps no such trouble any more: the person saw to it in
        // the moment between, and their try found the follower still busy with the
        // one before. Told as it is, the machine would wait for the person while its
        // connection would open. So it is not: the try is owed, and made a turn later.
        if case .unreachable(let machine, .needsThePerson) = action,
           let id = Machine.ID(machine),
           catalog.machines[machine] != nil,
           let connection = state.connections.records[id],
           connection.waitsFor == nil, connection.phase != .withoutKey {
            state.connections.records[id]?.owesATry = true

            return [.askSoon(id)]
        }

        // What an agent tells may say where its sessions' shells are, or that a session went.
        var told: (machine: CatalogMachine, facts: [String: CatalogFacts]?, sessions: [CatalogSession]?, statuses: [String: [CatalogProgramStatus]]?)?

        if case .told(let machine, _) = action {
            told = (machine, catalog.machines[machine]?.facts, catalog.machines[machine]?.mirror?.sessions, catalog.machines[machine]?.statuses)
        }

        // What the open tab's machine showed before, which says what was started
        // again since.
        let before = state.tab.open?.id.machine.catalog == action.machine ? catalog.machines[action.machine]?.view : nil
        let revision = catalog.machines[action.machine]?.mirror?.revision
        let changes = catalogReduce(catalog: &catalog, action: action)

        state.catalog = catalog

        // An answer to something the person asked settles it.
        if case .replied(let machine, let reply) = action {
            state.settle(reply, of: machine)
        }

        if let told, let now = catalog.machines[told.machine], now.facts != told.facts || now.mirror?.sessions != told.sessions {
            state.keepDirectories(of: told.machine)
        }

        if let told, let now = catalog.machines[told.machine], now.facts != told.facts || now.statuses != told.statuses {
            state.noteWhatIsInFront(on: told.machine)
        }

        if changes.reported != nil || changes.changed != nil {
            state.forgetOutcomes(of: action.machine)
        }

        // Each change of the list is kept as it comes. What changes all the time, the
        // titles and the folders, is kept with it, and when the app is left.
        var saving: [MobileEffect] = []

        if catalog.machines[action.machine]?.mirror?.revision != revision, let id = Machine.ID(action.machine) {
            saving = state.saveList(of: id)
        }

        return changes.effects.map(MobileEffect.catalog) + state.tellOpenTab(changes, of: action.machine, since: before) + saving

    case .tab(let action):
        // The tab's part asks what the rest of the state says of a tab, as it was
        // before the action.
        let before = state
        let (effects, machineToTry, sessionToStart) = tabReduce(tab: &state.tab, action: action) { before.facts(of: $0) }
        var result = effects.map(MobileEffect.tab)

        // A start is the person's own change, and shown at once as any.
        if case .startAgain = action {
            state.holdsLists = false
        }

        // The last answer the closed links waited for is in.
        if state.timeHeldFor == .answers, state.tab.asked.isEmpty {
            state.timeHeldFor = .nothing
            result.append(.presence(.giveBackBackgroundTime))
        }

        if let sessionToStart {
            result += state.askToStart(sessionToStart)
        }

        // Trying a tab whose machine is not connected tries its machine, as the
        // person's own try of it does.
        if let machineToTry {
            result += reduceConnections(state: &state, action: .tryAgain(machineToTry))
        }

        return result

    case .push(let action):
        return pushReduce(push: &state.push, action: action).map(MobileEffect.push)

    case .change(let action):
        // What the person changes themselves is shown at once, whoever holds the lists.
        if action != .putAwayWhatFailed {
            state.holdsLists = false
        }

        return state.take(action)

    // Nothing is held while the app is away: a screen that is not there says
    // nothing more of its drag. Besides the screen, a change of the person's own
    // lets go, leaving the app, and becoming active again.
    case .holdLists(let holds):
        state.holdsLists = holds && state.isThere

        return []

    case .askNow(let id, let now):
        guard let record = state.machines.record(id), state.connections.records[id]?.owesATry == true else {
            return []
        }

        return state.take(state.connections.open(record, with: state.machines.phoneKey, isThere: state.isThere, onThePersonsWord: false, at: now))

    // No trouble, so the shared library's part is not told: it would count a try
    // that failed, wait longer before the next and give up what the person asked.
    // It stays as it is, waiting for a try that is not being made, which the
    // machine's record remembers. A connection that is over owes nothing: what
    // belongs to its machine now asks anew.
    case .stoodBy(let machine, let standBy):
        guard standBy != .over, state.catalog?.machines[machine.catalog] != nil else {
            return []
        }

        state.connections.records[machine]?.owesATry = true

        return []
    }
}

/// What the connections' part makes of an action, with what only the whole state
/// can do about it: the keychain asked again, a trusted host key kept, and the
/// machines that may be asked now asked.
private nonisolated func reduceConnections(state: inout MobileState, action: ConnectionsAction) -> [MobileEffect] {
    let (asking, trusted, areLinksClosed) = connectionsReduce(
        connections: &state.connections,
        action: action,
        machines: state.machines,
        isThere: state.isThere
    )

    // The links the app let go of are closed: the time the system gave it is
    // given back, behind the answers that are still awaited of the machines.
    if areLinksClosed {
        guard state.timeHeldFor == .links, !state.tab.asked.isEmpty else {
            state.timeHeldFor = .nothing

            return [.presence(.giveBackBackgroundTime)]
        }

        state.timeHeldFor = .answers

        return []
    }

    // Whoever has a machine tried again while this phone's key is still awaited
    // has the keychain asked for it again: the machine waits for nothing else.
    var keychain: [MachinesEffect] = []

    switch action {
    case .tryAgain, .tryAll:
        keychain = state.machines.askingTheKeychainAgain()

    case .trust, .reported, .linksClosed:
        break
    }

    guard let trusted else {
        return keychain.map(MobileEffect.machines) + state.take(asking)
    }

    // Every machine listed at the key's place waits for the same key.
    let kept = state.machines.keep(trusted)
    let waiting = state.machines.records.filter { record in
        record.place == trusted.place && state.connections.records[record.id]?.phase.isAboutAHostKey == true
    }

    return state.take(asking) + kept.map(MobileEffect.machines) + state.open(waiting, onThePersonsWord: true)
}

nonisolated extension MobileState {
    /// Whether the app is in front.
    var isThere: Bool {
        presence == .there
    }

    /// Saves the machine that is being tried once it is connected: its host key was
    /// trusted, its login taken, and its agent answered.
    fileprivate mutating func saveWhatConnected() -> [MobileEffect] {
        guard let id = machines.tried,
              Standing(connection: connections.records[id], catalog: catalog?.machines[id.catalog]) == .connected else {
            return []
        }

        return machines.save(id).map(MobileEffect.machines) + saveList(of: id)
    }

    /// Has the connections and the agents follow what changed among the machines.
    fileprivate mutating func follow(_ changes: MachineChanges) -> [MobileEffect] {
        var effects: [MobileEffect] = []

        for id in changes.gone {
            effects += endCatalog(of: id) + connections.forget(id).map(MobileEffect.connections)
        }

        // A machine that is reached elsewhere or as somebody else may be another
        // machine, and one of another system has another agent: what was known of it
        // is dropped, and its agent is followed anew.
        let new = changes.toConnect.compactMap(machines.record)

        for record in new {
            effects += endCatalog(of: record.id) + connections.keep(record).map(MobileEffect.connections)
        }

        for id in changes.otherSystem {
            effects += endCatalog(of: id)
        }

        effects += open(new + changes.otherSystem.compactMap(machines.record), onThePersonsWord: false)

        // The keychain said what this run is called: the agents can be followed.
        if let zutto = changes.zutto, catalog == nil {
            self.zutto = zutto
            catalog = CatalogState(ofThePhone: zutto)
            effects += open(machines.records, onThePersonsWord: false)
        }

        switch changes.key {
        case nil:
            break

        case .settled:
            effects += open(machines.records.filter { connections.records[$0.id]?.phase.waitsForThePhoneKey == true }, onThePersonsWord: false)

        // Each machine's connection is another one now, so its agent is let go of, as
        // when the app is left, and returned to once the new key is there. One whose
        // way waited for the person is not left by that, and is owed its try.
        case .renewed:
            let (renewing, renewed) = connections.renewKey(machines: machines)

            effects += renewed.flatMap { leaveAgent(of: $0) }
            effects += renewing.map(MobileEffect.connections)

            for id in renewed where catalog?.machines[id.catalog]?.phase.waitsForThePerson == true {
                connections.records[id]?.owesATry = true
            }
        }

        return effects
    }

    fileprivate mutating func open(_ records: [MachineRecord], onThePersonsWord: Bool) -> [MobileEffect] {
        take(records.reduce(ConnectionsAsking.nothing) { asking, record in
            asking + connections.open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: onThePersonsWord)
        })
    }

    /// Carries what the connections' part decided on: its effects, and each machine
    /// that may be asked now is asked by whoever follows its agent.
    fileprivate mutating func take(_ asking: ConnectionsAsking) -> [MobileEffect] {
        asking.effects.map(MobileEffect.connections) + asking.machines.flatMap { ask($0) }
    }
}

// MARK: The agents

nonisolated extension MobileState {
    /// Has whoever follows a machine's agent ask for the machine's connection, now
    /// that it may be asked. What that takes depends on where the shared library's
    /// part is with the machine:
    ///
    /// | The machine's catalog | By itself | By itself, a try owed | On the person's word |
    /// |---|---|---|---|
    /// | None yet | `beginCatalog` | `beginCatalog` | `beginCatalog` |
    /// | Left, as the app was | `returned` | `returned` | `returned` |
    /// | `.connecting` | Nothing | `connect` | `connect` |
    /// | `.reconnecting` | Nothing: it waits for its own next try | `retryDue` | `retry` |
    /// | `.unreachable` | Nothing: it waits for the person | `retry` | `retry` |
    /// | `.ready` | Nothing | Nothing | Nothing: the link is proven |
    /// | `.ready`, its link gone | Nothing: it hears of it | Nothing | `retry`, which connects anew |
    ///
    /// A try is owed when the follower asked before and was told to stand by, or when
    /// the connection let go of what it waited for the person with and nobody told
    /// the follower (`ConnectionRecord.owesATry`). `retryDue` then is the try its
    /// wait had come due for: the tries are not counted anew, and no wait begins. A
    /// `connect` for a machine whose handler connects already does nothing.
    ///
    /// - Returns: The effects. None before the keychain said what this run is
    ///   called: every machine is asked when it does.
    fileprivate mutating func ask(_ asked: ConnectionsAsking.Machine) -> [MobileEffect] {
        guard var catalog else {
            return []
        }

        let machine = asked.id.catalog
        let isOwed = connections.records[asked.id]?.owesATry == true

        defer {
            self.catalog = catalog
            connections.records[asked.id]?.owesATry = false

            // Asked anew, the machine is one being connected to: what its last try
            // came to is behind. One that is tried again as its wait says keeps
            // showing what was wrong.
            if catalog.machines[machine]?.phase == .connecting {
                connections.askAnew(asked.id)
            }
        }

        guard catalog.machines[machine] != nil else {
            return beginCatalog(of: machine, in: &catalog).map(MobileEffect.catalog)
        }

        // It does nothing for a machine that was not left.
        let returning = catalogReduce(catalog: &catalog, action: .returned(machine)).effects

        guard returning.isEmpty else {
            return returning.map(MobileEffect.catalog)
        }

        let action: CatalogAction?

        switch catalog.machines[machine]?.phase {
        case .connecting:
            return asked.onThePersonsWord || isOwed ? [.catalog(.connect(machine))] : []

        case .reconnecting:
            action = asked.onThePersonsWord ? .retry(machine) : isOwed ? .retryDue(machine) : nil

        case .unreachable:
            action = asked.onThePersonsWord || isOwed ? .retry(machine) : nil

        // An agent that is followed over a link that went has not heard of it yet. The
        // person's try does not wait for that: the agent is connected to anew.
        case .ready:
            action = asked.onThePersonsWord && connections.records[asked.id]?.phase.hasLink != true ? .retry(machine) : nil

        case nil:
            action = nil
        }

        guard let action else {
            return []
        }

        return catalogReduce(catalog: &catalog, action: action).effects.map(MobileEffect.catalog)
    }

    /// The app is left: every agent is let go of, with what was asked of it and not
    /// answered. What was shown of each stays.
    fileprivate mutating func leaveAgents() -> [MobileEffect] {
        machines.records.flatMap { leaveAgent(of: $0.id) }
    }

    /// Lets go of one machine's agent, to return to it later.
    fileprivate mutating func leaveAgent(of id: Machine.ID) -> [MobileEffect] {
        guard var catalog else {
            return []
        }

        let effects = catalogReduce(catalog: &catalog, action: .left(id.catalog)).effects

        self.catalog = catalog

        return effects.map(MobileEffect.catalog)
    }

    /// Stops following a machine's agent, and forgets what it told: the machine went,
    /// or what is listed under its id may be another machine now. As on the Mac,
    /// this is the one change to the shared library's part that its reducer does not
    /// make.
    fileprivate mutating func endCatalog(of id: Machine.ID) -> [MobileEffect] {
        guard catalog?.machines[id.catalog] != nil else {
            return []
        }

        let seenUnder = seenKey(of: id)

        catalog?.machines[id.catalog] = nil
        directories[id] = nil
        fronted[id] = nil

        // Nothing says any more what became of what was asked of it.
        changes.asked[id] = nil

        // What was seen is the catalog's, and goes with the last machine that shows it.
        if catalog?.machines.values.contains(where: { $0.view?.id == seenUnder }) != true {
            seen[seenUnder] = nil
        }

        return [.catalog(.disconnect(id.catalog))]
    }

    /// Keeps where the agent of a machine said its sessions' shells are, now that it
    /// told something: what it says now, over what it said before, of the sessions
    /// the machine still has.
    fileprivate mutating func keepDirectories(of machine: CatalogMachine) {
        guard let id = Machine.ID(machine), let known = catalog?.machines[machine] else {
            return
        }

        var kept = directories[id] ?? [:]

        for (session, facts) in known.facts {
            if let directory = facts.directory, !directory.isEmpty {
                kept[session] = directory
            }
        }

        if !kept.isEmpty {
            let sessions = Set(known.mirror?.sessions.map(\.id) ?? [])

            kept = kept.filter { sessions.contains($0.key) }
        }

        if kept != directories[id] ?? [:] {
            directories[id] = kept.isEmpty ? nil : kept
        }
    }
}

nonisolated extension CatalogPhase {
    /// Whether the way to the machine waits for the person, so that leaving the
    /// machine leaves it as it is.
    var waitsForThePerson: Bool {
        if case .unreachable(.needsThePerson) = self {
            return true
        }

        return false
    }
}
