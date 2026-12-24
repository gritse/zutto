//
//  ConnectionsReducer.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Applies an action to where the engine is with the machines. It reads the machines
/// and changes none of them.
///
/// - Parameters:
///   - machines: The machines and this phone's key, as they are now.
///   - isThere: Whether the app was in front yet. Until then nothing is asked of a
///     machine.
/// - Returns: The effects, and the host key the person trusted, which the machines'
///   part of the state keeps.
nonisolated func connectionsReduce(
    connections: inout ConnectionsState,
    action: ConnectionsAction,
    machines: MachinesState,
    isThere: Bool
) -> (effects: [ConnectionsEffect], trusted: KnownHost?) {
    switch action {
    case .tryAgain(let id):
        guard let record = machines.record(id) else {
            break
        }

        // A login that is under way is the try.
        if case .underWay = connections.logins[id] {
            break
        }

        return (connections.logIn(to: record, with: machines.phoneKey, isThere: isThere), nil)

    // Only the key the machine shows now is trusted, and only by the question that
    // showed it: one about a key it showed before does nothing. And only where no key
    // is kept: a kept key is never replaced by a question.
    case .trust(let question):
        guard machines.unreadable.isEmpty,
              let record = machines.record(question.machine),
              machines.hostKey(at: record.place) == nil,
              let shown = connections.logins[question.machine]?.unknownHostKey,
              HostKeyQuestion(machine: question.machine, showing: shown) == question else {
            break
        }

        return ([], KnownHost(host: record.host, port: record.port, key: shown))

    case .loginEnded(let id, let attempt, let end):
        guard connections.logins[id] == .underWay(attempt: attempt) else {
            break
        }

        switch end {
        case .loggedIn:
            connections.logins[id] = .loggedIn

        case .noKey:
            connections.logins[id] = .withoutKey

        // A login that was cancelled is neither shown nor tried again by itself. It
        // is over all the same: the machine waits, and the person can have it asked.
        case .failed(.cancelled):
            connections.logins[id] = .waiting

        case .failed(let trouble):
            connections.logins[id] = .failed(trouble)

            // This login was asked while no host key was kept for the machine's place,
            // and one was trusted meanwhile, for another machine there. So it is asked
            // again with that key: the machine logs in when it showed the same one, and
            // another key is refused as changed, never asked about.
            if case .unknownHostKey = trouble, let record = machines.record(id), machines.hostKey(at: record.place) != nil {
                return (connections.logIn(to: record, with: machines.phoneKey, isThere: isThere), nil)
            }
        }
    }

    return ([], nil)
}

nonisolated extension ConnectionsState {
    /// Begins a login to a machine, in place of one that is under way: once the app
    /// was in front, and only when this phone has a key.
    ///
    /// - Returns: The effects.
    mutating func logIn(to record: MachineRecord, with key: PhoneKeyState, isThere: Bool) -> [ConnectionsEffect] {
        var effects = giveUp(record.id)

        guard isThere else {
            logins[record.id] = .waiting

            return effects
        }

        switch key {
        case .awaited, .making:
            logins[record.id] = .waiting

        case .unusable:
            logins[record.id] = .withoutKey

        case .ready:
            attempts += 1
            logins[record.id] = .underWay(attempt: attempts)

            effects.append(.logIn(LoginRequest(
                machine: record.id,
                attempt: attempts,
                host: record.host,
                port: record.port,
                user: record.user
            )))
        }

        return effects
    }

    /// Forgets a machine that went, and gives up its login.
    ///
    /// - Returns: The effects.
    mutating func forget(_ machine: Machine.ID) -> [ConnectionsEffect] {
        let effects = giveUp(machine)

        logins[machine] = nil

        return effects
    }

    /// The effect that gives up the machine's login, when one is under way.
    private func giveUp(_ machine: Machine.ID) -> [ConnectionsEffect] {
        if case .underWay(let attempt) = logins[machine] {
            return [.giveUp(attempt: attempt)]
        }

        return []
    }
}
