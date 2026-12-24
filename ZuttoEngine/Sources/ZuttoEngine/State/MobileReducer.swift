//
//  MobileReducer.swift
//  ZuttoEngine
//

/// Applies an action to what the engine knows. Each part has a reducer of its own, and
/// what one part's change means for the other is decided here: a machine that came is
/// logged in to, one that went has its login given up, a host key the person trusted
/// is kept, and a key of this phone's lets the machines that waited for it go on.
nonisolated func mobileReduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
    switch action {
    case .launched:
        return state.machines.reading().map(MobileEffect.machines)

    case .becameActive:
        let reading = state.machines.readingAgain().map(MobileEffect.machines)

        guard !state.isThere else {
            return reading
        }

        state.isThere = true

        return reading + state.logIn(to: state.machines.records).map(MobileEffect.connections)

    case .machines(let action):
        let (effects, changes) = machinesReduce(machines: &state.machines, action: action)

        return effects.map(MobileEffect.machines) + state.follow(changes).map(MobileEffect.connections)

    case .connections(let action):
        let (effects, trusted) = connectionsReduce(
            connections: &state.connections,
            action: action,
            machines: state.machines,
            isThere: state.isThere
        )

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
            record.place == trusted.place && state.connections.logins[record.id]?.isAboutAHostKey == true
        }

        return effects.map(MobileEffect.connections)
            + kept.map(MobileEffect.machines)
            + state.logIn(to: waiting).map(MobileEffect.connections)
    }
}

nonisolated extension MobileState {
    /// Has the connections follow what changed among the machines.
    fileprivate mutating func follow(_ changes: MachineChanges) -> [ConnectionsEffect] {
        var effects = changes.gone.flatMap { connections.forget($0) }

        effects += logIn(to: changes.toLogIn.compactMap(machines.record))

        switch changes.key {
        case nil:
            break

        case .settled:
            effects += logIn(to: machines.records.filter { connections.logins[$0.id]?.waitsForThePhoneKey == true })

        // A machine that waits for its host key was asked for no login, and is asked
        // for none now.
        case .renewed:
            effects += logIn(to: machines.records.filter { connections.logins[$0.id]?.isAboutAHostKey != true })
        }

        return effects
    }

    fileprivate mutating func logIn(to records: [MachineRecord]) -> [ConnectionsEffect] {
        records.flatMap { connections.logIn(to: $0, with: machines.phoneKey, isThere: isThere) }
    }
}
