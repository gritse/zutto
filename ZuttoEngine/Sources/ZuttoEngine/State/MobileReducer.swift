//
//  MobileReducer.swift
//  ZuttoEngine
//

/// Applies an action to what the engine knows. Each part has a reducer of its own, and
/// what one part's change means for the other is decided here: a machine that came
/// gets a connection, one that went has its connection ended, a host key the person
/// trusted is kept, and a key of this phone's lets the machines that waited for it go
/// on. So is what the app being there or away means for the connections.
nonisolated func mobileReduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
    let holds = state.connections.holds
    let effects = reduce(state: &state, action: action)

    // Until when a machine is held back is told to its connection before anything
    // else of the same pass, so that what is asked next is held to it.
    return state.connections.holdEffects(since: holds).map(MobileEffect.connections) + effects
}

/// The reducer itself, without what tells the connections of their holds.
private nonisolated func reduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
    switch action {
    case .launched:
        return state.machines.reading().map(MobileEffect.machines)

    case .becameActive(let now):
        let reading = state.machines.readingAgain().map(MobileEffect.machines)

        // Active again after it only was inactive: nothing was left, so nothing
        // returns.
        guard state.presence != .there else {
            return reading
        }

        state.presence = .there

        // The connections' owner is told that the app is there before anything is
        // asked for.
        return reading + state.connections.arrive(at: now, machines: state.machines).map(MobileEffect.connections)

    // In this order: the system is asked for time; the connections' owner is told, so
    // that nothing is made from now on; and then the links are closed, each once what
    // was sent on it has left.
    case .enteredBackground:
        guard state.presence == .there else {
            return []
        }

        state.presence = .away
        state.connections.leave()

        return [.presence(.holdBackgroundTime), .connections(.away), .connections(.closeLinks)]

    case .backgroundTimeEnds:
        return [.connections(.closeLinksNow), .presence(.giveBackBackgroundTime)]

    case .networkChanged(let now):
        guard state.presence == .there else {
            return []
        }

        return state.connections.followNetwork(at: now, machines: state.machines).map(MobileEffect.connections)

    case .machines(let action):
        let (effects, changes) = machinesReduce(machines: &state.machines, action: action)

        return effects.map(MobileEffect.machines) + state.follow(changes).map(MobileEffect.connections)

    case .connections(let action):
        let (effects, trusted, areLinksClosed) = connectionsReduce(
            connections: &state.connections,
            action: action,
            machines: state.machines,
            isThere: state.isThere
        )

        // The links the app let go of are closed: the time the system gave it is
        // given back.
        if areLinksClosed {
            return [.presence(.giveBackBackgroundTime)]
        }

        // Whoever has a machine tried again while this phone's key is still awaited
        // has the keychain asked for it again: the machine waits for nothing else.
        var asking: [MachinesEffect] = []

        if case .tryAgain = action {
            asking = state.machines.askingTheKeychainAgain()
        }

        guard let trusted else {
            return asking.map(MobileEffect.machines) + effects.map(MobileEffect.connections)
        }

        // Every machine listed at the key's place waits for the same key.
        let kept = state.machines.keep(trusted)
        let waiting = state.machines.records.filter { record in
            record.place == trusted.place && state.connections.records[record.id]?.phase.isAboutAHostKey == true
        }

        return effects.map(MobileEffect.connections)
            + kept.map(MobileEffect.machines)
            + state.open(waiting, onThePersonsWord: true).map(MobileEffect.connections)
    }
}

nonisolated extension MobileState {
    /// Whether the app is in front.
    var isThere: Bool {
        presence == .there
    }

    /// Has the connections follow what changed among the machines.
    fileprivate mutating func follow(_ changes: MachineChanges) -> [ConnectionsEffect] {
        var effects = changes.gone.flatMap { connections.forget($0) }
        let new = changes.toConnect.compactMap(machines.record)

        effects += new.flatMap { connections.keep($0) }
        effects += open(new, onThePersonsWord: false)

        switch changes.key {
        case nil:
            break

        case .settled:
            effects += open(machines.records.filter { connections.records[$0.id]?.phase.waitsForThePhoneKey == true }, onThePersonsWord: false)

        case .renewed:
            effects += connections.renewKey(machines: machines)
        }

        return effects
    }

    fileprivate mutating func open(_ records: [MachineRecord], onThePersonsWord: Bool) -> [ConnectionsEffect] {
        records.flatMap { connections.open($0, with: machines.phoneKey, isThere: isThere, onThePersonsWord: onThePersonsWord) }
    }
}
