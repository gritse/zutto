//
//  ConnectionsReducer.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Applies an action to where the engine is with the machines' connections. It reads
/// the machines and changes none of them.
///
/// It decides no retry: a connection that failed or ended stays so until the person,
/// a return to the app or a change of the network has it asked for again. What it
/// decides is until when nothing asks a machine but the person
/// (`ConnectionRecord.heldBackUntil`), which the connection is told.
///
/// - Parameters:
///   - machines: The machines and this phone's key, as they are now.
///   - isThere: Whether the app is in front. Otherwise nothing is asked of a machine.
/// - Returns: The effects; the host key the person trusted, which the machines' part
///   of the state keeps; and whether the links the app let go of are all closed,
///   which is when the time the system gave it is given back.
nonisolated func connectionsReduce(
    connections: inout ConnectionsState,
    action: ConnectionsAction,
    machines: MachinesState,
    isThere: Bool
) -> (effects: [ConnectionsEffect], trusted: KnownHost?, areLinksClosed: Bool) {
    switch action {
    case .tryAgain(let id):
        guard let record = machines.record(id) else {
            break
        }

        return (connections.open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: true), nil, false)

    // Only the key the machine shows now is trusted, and only by the question that
    // showed it: one about a key it showed before does nothing. And only where no key
    // is kept: a kept key is never replaced by a question.
    case .trust(let question):
        guard machines.unreadable.isEmpty,
              let record = machines.record(question.machine),
              machines.hostKey(at: record.place) == nil,
              let shown = connections.records[question.machine]?.phase.unknownHostKey,
              HostKeyQuestion(machine: question.machine, showing: shown) == question else {
            break
        }

        return ([], KnownHost(host: record.host, port: record.port, key: shown), false)

    case .reported(let id, let number, let report, let now):
        guard connections.records[id]?.number == number else {
            break
        }

        return (connections.take(report, of: id, at: now, machines: machines, isThere: isThere), nil, false)

    case .linksClosed:
        return ([], nil, true)
    }

    return ([], nil, false)
}

nonisolated extension ConnectionsState {
    /// Numbers a connection for a machine that is new, or is reached elsewhere, as
    /// another user or with another key of this phone's now, in place of the one it
    /// had.
    ///
    /// - Returns: The effects.
    mutating func keep(_ record: MachineRecord) -> [ConnectionsEffect] {
        let effects = end(record.id)

        numbered += 1
        records[record.id] = ConnectionRecord(number: numbered)

        return effects + [
            .keep(ConnectionRequest(machine: record.id, connection: numbered, host: record.host, port: record.port, user: record.user)),
        ]
    }

    /// Forgets a machine that went, and ends its connection.
    ///
    /// - Returns: The effects.
    mutating func forget(_ machine: Machine.ID) -> [ConnectionsEffect] {
        let effects = end(machine)

        records[machine] = nil

        return effects
    }

    /// Asks for a machine's connection: once the app is in front, and only when this
    /// phone has a key.
    ///
    /// - Parameters:
    ///   - onThePersonsWord: Whether the person asked, or did what the connection
    ///     waited for: a trouble it kept is let go of then, the machine is asked also
    ///     while it is held back, and a link that is there is proven. Without it a
    ///     connection that keeps a trouble is left alone, and so is a machine that is
    ///     held back at `now`.
    ///   - now: The moment, where what asks has one.
    /// - Returns: The effects.
    mutating func open(
        _ record: MachineRecord,
        with key: PhoneKeyState,
        isThere: Bool,
        onThePersonsWord: Bool,
        at now: ContinuousClock.Instant? = nil
    ) -> [ConnectionsEffect] {
        guard isThere, let connection = records[record.id] else {
            return []
        }

        if connection.phase.hasLink {
            return onThePersonsWord ? [.prove(connection: connection.number)] : []
        }

        // A try that is under way is the try.
        if connection.phase == .trying {
            return []
        }

        // What the connection keeps stays until the person acts, and nothing asks by
        // itself a machine that is held back.
        if !onThePersonsWord, connection.waitsFor != nil || connection.isHeldBack(at: now) {
            return []
        }

        let goAhead: [ConnectionsEffect] = onThePersonsWord ? [.goAhead(connection: connection.number)] : []

        // The person's try is a try whenever they ask: what the connection kept is
        // let go of, and the cuts count anew.
        if onThePersonsWord {
            records[record.id]?.waitsFor = nil
            records[record.id]?.cuts = []
        }

        switch key {
        case .awaited, .making:
            records[record.id]?.phase = .idle

            return goAhead

        case .unusable:
            records[record.id]?.phase = .withoutKey

            return goAhead

        case .ready:
            return goAhead + [.open(connection: connection.number)]
        }
    }

    /// Another key is being made for this phone: nothing that was made with the one
    /// before is of use any more, so every machine gets a connection anew, as one
    /// that is reached as somebody else, and is asked once the new key is there. A
    /// machine that waits for its host key was asked for no login, and stays as it is.
    ///
    /// - Returns: The effects.
    mutating func renewKey(machines: MachinesState) -> [ConnectionsEffect] {
        machines.records
            .filter { records[$0.id]?.phase.isAboutAHostKey != true }
            .flatMap { keep($0) }
    }

    /// The app was left: its links are let go of, and no machine is asked anything
    /// from now on. A try that is under way goes on for the time the leaving has, and
    /// says what it came to. What failed stays what it was, as leaving mends nothing.
    mutating func leave() {
        for (id, connection) in records where connection.phase.hasLink || connection.phase == .resting {
            records[id]?.phase = .idle
        }
    }

    /// The app is in front, for the first time or after it was left: every machine's
    /// connection is asked for, but one that keeps a trouble or is held back. Of the
    /// troubles, a return asks again what leaving the app may have mended
    /// (`SSHTrouble.isAskedAgainAtAReturn`), unless the machine is held back.
    ///
    /// A try that was under way when the app was left, and still is, is the return's
    /// try: nothing is asked beside it.
    ///
    /// - Returns: The effects.
    mutating func arrive(at now: ContinuousClock.Instant, machines: MachinesState) -> [ConnectionsEffect] {
        [.there] + machines.records.flatMap { record -> [ConnectionsEffect] in
            guard let connection = records[record.id], connection.phase != .trying else {
                return []
            }

            guard let kept = connection.waitsFor, case .ready = machines.phoneKey else {
                return open(record, with: machines.phoneKey, isThere: true, onThePersonsWord: false, at: now)
            }

            guard kept.isAskedAgainAtAReturn, !connection.isHeldBack(at: now) else {
                return []
            }

            return [.askAgain(connection: connection.number)]
        }
    }

    /// The network changed under the app in front: a link that is there is proven,
    /// and a connection that has none is asked for, unless it keeps a trouble or is
    /// held back. A try under way goes on.
    ///
    /// - Returns: The effects.
    mutating func followNetwork(at now: ContinuousClock.Instant, machines: MachinesState) -> [ConnectionsEffect] {
        machines.records.flatMap { record -> [ConnectionsEffect] in
            guard let connection = records[record.id] else {
                return []
            }

            if connection.phase.hasLink {
                return [.prove(connection: connection.number)]
            }

            return open(record, with: machines.phoneKey, isThere: true, onThePersonsWord: false, at: now)
        }
    }

    /// The moment until which each connection is held back, by its number.
    var holds: [Int: ContinuousClock.Instant] {
        var holds: [Int: ContinuousClock.Instant] = [:]

        for connection in records.values {
            holds[connection.number] = connection.heldBackUntil
        }

        return holds
    }

    /// The effects that tell the connections until when they are held back now,
    /// where that is another moment than before, or none any more.
    func holdEffects(since before: [Int: ContinuousClock.Instant]) -> [ConnectionsEffect] {
        records.values
            .filter { before[$0.number] != $0.heldBackUntil }
            .sorted { $0.number < $1.number }
            .map { .holdBack(connection: $0.number, until: $0.heldBackUntil) }
    }

    /// Takes what a machine's connection reported.
    ///
    /// - Returns: The effects.
    fileprivate mutating func take(
        _ report: ConnectionReport,
        of id: Machine.ID,
        at now: ContinuousClock.Instant,
        machines: MachinesState,
        isThere: Bool
    ) -> [ConnectionsEffect] {
        switch report {
        case .trying:
            records[id]?.phase = .trying

        case .opened:
            records[id]?.phase = .open
            records[id]?.waitsFor = nil
            records[id]?.loginNotTakenAt = nil
            records[id]?.cuts = []
            records[id]?.notRun = nil

        // The machine took the login, and the app was away by then.
        case .unused:
            records[id]?.phase = .idle
            records[id]?.waitsFor = nil
            records[id]?.loginNotTakenAt = nil
            records[id]?.cuts = []
            records[id]?.notRun = nil

        case .noKey:
            records[id]?.phase = machines.phoneKey == .unusable ? .withoutKey : .idle

        // The moment a machine was held back until is over, with the app in front. A
        // machine whose try is owed (`heldBack`) is asked now, once and by itself, as
        // nothing else would. A machine that failed is not: nothing is tried again by
        // itself. And one that waits for the person waits on, a refused login for the
        // next return.
        case .pauseOver:
            guard let record = machines.record(id), records[id]?.phase == .heldBack else {
                break
            }

            return open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: false, at: now)

        // A try that whoever made it gave up is neither shown nor made again by
        // itself. It is over all the same: the machine waits as it did before.
        case .failed(.cancelled):
            let waitsFor = records[id]?.waitsFor

            records[id]?.phase = waitsFor.map(ConnectionPhase.failed) ?? .idle

        case .failed(let trouble):
            let hadRefused = records[id]?.waitsFor == .loginRefused

            records[id]?.phase = .failed(trouble)
            records[id]?.waitsFor = trouble.waitsForThePerson ? trouble : nil

            // The machine was asked for a login and did not take it: it refused the
            // key, or it had refused it before and did not finish this login in time.
            if trouble == .loginRefused || (trouble == .tooSlow && hadRefused) {
                records[id]?.loginNotTakenAt = now
            }

            // This try was made while no host key was kept for the machine's place,
            // and one was trusted meanwhile, for another machine there. So it is made
            // again with that key: the machine logs in when it showed the same one,
            // and another key is refused as changed, never asked about.
            if case .unknownHostKey = trouble, let record = machines.record(id), machines.hostKey(at: record.place) != nil {
                return open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: true)
            }

        case .cut:
            cut(id, at: now)

        case .doubted:
            if records[id]?.phase == .open {
                records[id]?.phase = .doubted
            }

        case .proven:
            if records[id]?.phase == .doubted {
                records[id]?.phase = .open
            }

        case .unproven:
            records[id]?.phase = .unproven

        case .rested:
            records[id]?.phase = .resting

        case .ended(let end):
            records[id]?.phase = .failed(.ended(end))

        case .notRun(let trouble):
            records[id]?.notRun = trouble

        case .ran:
            records[id]?.notRun = nil
        }

        return []
    }

    /// The app's leaving gave a try up before the machine answered. Nothing is known
    /// of the machine by that: it is as one that was not asked yet, and the return
    /// asks it again at once. A connection that kept a trouble through the try waits
    /// for that as before.
    ///
    /// This phone's key may have been offered in the try, though, so the cuts are
    /// counted, and the third within the pause holds the machine back. A try that
    /// asked a machine again which had refused the key counts as a login it did not
    /// take at once. A machine that is held back now, by this cut or since before,
    /// is owed its try (`ConnectionPhase.heldBack`).
    private mutating func cut(_ id: Machine.ID, at now: ContinuousClock.Instant) {
        guard var connection = records[id] else {
            return
        }

        connection.cuts = connection.cuts.filter { now - $0 < ConnectionTimes.refusedLoginPause } + [now]

        if connection.waitsFor == .loginRefused {
            connection.loginNotTakenAt = now
        }

        if let waitsFor = connection.waitsFor {
            connection.phase = .failed(waitsFor)
        } else {
            connection.phase = connection.isHeldBack(at: now) ? .heldBack : .idle
        }

        records[id] = connection
    }

    /// The effect that ends the machine's connection, when it has one.
    private func end(_ machine: Machine.ID) -> [ConnectionsEffect] {
        records[machine].map { [.end(connection: $0.number)] } ?? []
    }
}
