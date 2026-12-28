//
//  ConnectionsReducer.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Applies an action to where the engine is with the machines' connections. It reads
/// the machines and changes none of them.
///
/// It decides no retry and makes no try: whoever follows a machine's agent asks for
/// its connection, and decides when to ask again. What is decided here is whether a
/// machine may be asked at all, and on whose word (`ConnectionsAsking`): once the app
/// is in front, this phone has a key, and nothing waits for the person. And until
/// when nothing asks a machine but the person (`ConnectionRecord.heldBackUntil`),
/// which the connection is told.
///
/// - Parameters:
///   - machines: The machines and this phone's key, as they are now.
///   - isThere: Whether the app is in front. Otherwise nothing is asked of a machine.
/// - Returns: The effects with the machines that may be asked now; the host key the
///   person trusted, which the machines' part of the state keeps; and whether the
///   links the app let go of are all closed, which is when the time the system gave
///   it is given back.
nonisolated func connectionsReduce(
    connections: inout ConnectionsState,
    action: ConnectionsAction,
    machines: MachinesState,
    isThere: Bool
) -> (asking: ConnectionsAsking, trusted: KnownHost?, areLinksClosed: Bool) {
    switch action {
    case .tryAgain(let id):
        guard let record = machines.record(id) else {
            break
        }

        return (connections.open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: true), nil, false)

    case .tryAll:
        let asking = machines.records.reduce(ConnectionsAsking.nothing) { asking, record in
            asking + connections.open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: true)
        }

        return (asking, nil, false)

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

        return (.nothing, KnownHost(host: record.host, port: record.port, key: shown), false)

    case .reported(let id, let number, let report, let now):
        guard connections.records[id]?.number == number else {
            break
        }

        return (connections.take(report, of: id, at: now, machines: machines, isThere: isThere), nil, false)

    case .linksClosed:
        return (.nothing, nil, true)
    }

    return (.nothing, nil, false)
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

    /// Decides whether a machine's connection may be asked for: once the app is in
    /// front, and only when this phone has a key. Nothing is asked here: a machine
    /// that may be asked is handed back, for whoever follows its agent to ask.
    ///
    /// - Parameters:
    ///   - onThePersonsWord: Whether the person asked, or did what the connection
    ///     waited for: a trouble it kept is let go of then, the machine may be asked
    ///     also while it is held back, and a link that is there is proven. Without it
    ///     a connection that keeps a trouble is left alone, and so is a machine that
    ///     is held back at `now`.
    ///   - now: The moment, where what asks has one.
    /// - Returns: The effects, and the machine when it may be asked.
    mutating func open(
        _ record: MachineRecord,
        with key: PhoneKeyState,
        isThere: Bool,
        onThePersonsWord: Bool,
        at now: ContinuousClock.Instant? = nil
    ) -> ConnectionsAsking {
        guard isThere, let connection = records[record.id] else {
            return .nothing
        }

        let machine = ConnectionsAsking.Machine(id: record.id, onThePersonsWord: onThePersonsWord)

        // Whoever asks rides the link that is there. On the person's word it is
        // proven first, and whoever asks waits for the proof.
        if connection.phase.hasLink {
            return ConnectionsAsking(effects: onThePersonsWord ? [.prove(connection: connection.number)] : [], machines: [machine])
        }

        // A try that is under way is the try: whoever asks waits for it.
        if connection.phase == .trying {
            return ConnectionsAsking(machines: [machine])
        }

        // What the connection keeps stays until the person acts, and nothing asks by
        // itself a machine that is held back.
        if !onThePersonsWord, connection.waitsFor != nil || connection.isHeldBack(at: now) {
            return .nothing
        }

        let goAhead: [ConnectionsEffect] = onThePersonsWord ? [.goAhead(connection: connection.number)] : []

        // The person's try is a try whenever they ask: what the connection kept is
        // let go of, and the cuts count anew.
        if onThePersonsWord {
            records[record.id]?.waitsFor = nil
            records[record.id]?.cuts = []
        }

        switch key {
        // Without a key nothing is asked. The person's go-ahead is not lost: the
        // machine is asked for them once the key is there.
        case .awaited, .making:
            records[record.id]?.phase = .idle
            records[record.id]?.owesATry = connection.owesATry || onThePersonsWord

            return ConnectionsAsking(effects: goAhead)

        case .unusable:
            records[record.id]?.phase = .withoutKey
            records[record.id]?.owesATry = connection.owesATry || onThePersonsWord

            return ConnectionsAsking(effects: goAhead)

        // Their try passes a hold, which is lifted until it begins.
        case .ready:
            records[record.id]?.letsATryThrough = connection.letsATryThrough || onThePersonsWord

            return ConnectionsAsking(effects: goAhead, machines: [machine])
        }
    }

    /// Another key is being made for this phone: nothing that was made with the one
    /// before is of use any more, so every machine gets a connection anew, as one
    /// that is reached as somebody else, and is asked once the new key is there. A
    /// machine that waits for its host key was asked for no login, and stays as it is.
    ///
    /// - Returns: The effects, and the machines whose connections are others now.
    mutating func renewKey(machines: MachinesState) -> (effects: [ConnectionsEffect], renewed: [Machine.ID]) {
        let renewed = machines.records.filter { records[$0.id]?.phase.isAboutAHostKey != true }

        return (renewed.flatMap { keep($0) }, renewed.map(\.id))
    }

    /// The app was left: its links are let go of, and no machine is asked anything
    /// from now on. A try that is under way goes on for the time the leaving has, and
    /// says what it came to. What failed stays what it was, as leaving mends nothing.
    mutating func leave() {
        for (id, connection) in records {
            records[id]?.letsATryThrough = false

            if connection.phase.hasLink || connection.phase == .resting {
                records[id]?.phase = .idle
            }
        }
    }

    /// The app is in front, for the first time or after it was left: every machine
    /// may be asked, but one that keeps a trouble or is held back. Of the troubles, a
    /// return asks again what leaving the app may have mended
    /// (`SSHTrouble.isAskedAgainAtAReturn`), unless the machine is held back: the
    /// one try the engine begins itself (`askAgain`), as the trouble stays kept
    /// through it, and whoever follows the agent is told to try, and waits for it.
    ///
    /// A try that was under way when the app was left, and still is, is the return's
    /// try: whoever asks waits for it, and nothing is asked beside it.
    ///
    /// - Returns: The effects, the connections' owner told first that the app is
    ///   there, and the machines that may be asked.
    mutating func arrive(at now: ContinuousClock.Instant, machines: MachinesState) -> ConnectionsAsking {
        var asking = ConnectionsAsking(effects: [.there])

        for record in machines.records {
            guard let connection = records[record.id] else {
                continue
            }

            guard let kept = connection.waitsFor, connection.phase != .trying, case .ready = machines.phoneKey else {
                asking = asking + open(record, with: machines.phoneKey, isThere: true, onThePersonsWord: false, at: now)

                continue
            }

            if kept.isAskedAgainAtAReturn {
                asking = asking + askAgain(record.id, connection, at: now)
            }
        }

        return asking
    }

    /// The one try the engine begins itself, unless the machine is held back.
    private func askAgain(_ machine: Machine.ID, _ connection: ConnectionRecord, at now: ContinuousClock.Instant) -> ConnectionsAsking {
        guard !connection.isHeldBack(at: now) else {
            return .nothing
        }

        return ConnectionsAsking(
            effects: [.askAgain(connection: connection.number)],
            machines: [ConnectionsAsking.Machine(id: machine, onThePersonsWord: true)]
        )
    }

    /// The network changed under the app in front: a link that is there is proven,
    /// and a machine may be asked, unless it keeps a trouble or is held back. Of the
    /// troubles, another machine's host key is asked again, as at a return
    /// (`SSHTrouble.isAskedAgainOnAnotherNetwork`).
    /// Whoever follows its agent is told of the change apart from this, and tries at
    /// once what it waits to try again (`RetryTiming.onWake`).
    ///
    /// - Returns: The effects, and the machines that may be asked.
    mutating func followNetwork(at now: ContinuousClock.Instant, machines: MachinesState) -> ConnectionsAsking {
        var asking = ConnectionsAsking.nothing

        for record in machines.records {
            guard let connection = records[record.id] else {
                continue
            }

            if connection.phase.hasLink {
                asking.effects.append(.prove(connection: connection.number))
            }

            if connection.waitsFor?.isAskedAgainOnAnotherNetwork == true, connection.phase != .trying, case .ready = machines.phoneKey {
                asking = asking + askAgain(record.id, connection, at: now)

                continue
            }

            asking = asking + open(record, with: machines.phoneKey, isThere: true, onThePersonsWord: false, at: now)
        }

        return asking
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
    /// - Returns: The effects, and the machine when it may be asked for what it
    ///   reported.
    fileprivate mutating func take(
        _ report: ConnectionReport,
        of id: Machine.ID,
        at now: ContinuousClock.Instant,
        machines: MachinesState,
        isThere: Bool
    ) -> ConnectionsAsking {
        switch report {
        // The try the person's go-ahead let through a hold has begun: the hold holds
        // again.
        case .trying:
            records[id]?.phase = .trying
            records[id]?.letsATryThrough = false

        // A machine that takes a login it had refused waits for the person no more.
        // Whoever follows its agent may still say so, as it was told when it asked:
        // it is owed a try, and the machine may be asked for it at once.
        case .opened:
            let hadKept = records[id]?.waitsFor != nil

            records[id]?.phase = .open
            records[id]?.waitsFor = nil
            records[id]?.failedWith = nil
            records[id]?.loginNotTakenAt = nil
            records[id]?.cuts = []
            records[id]?.notRun = nil

            if hadKept, let record = machines.record(id) {
                records[id]?.owesATry = true

                return open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: false, at: now)
            }

        // The machine took the login, and the app was away by then: the same, at the
        // return.
        case .unused:
            let isOwed = records[id]?.owesATry == true || records[id]?.waitsFor != nil

            records[id]?.owesATry = isOwed
            records[id]?.phase = .idle
            records[id]?.waitsFor = nil
            records[id]?.failedWith = nil
            records[id]?.loginNotTakenAt = nil
            records[id]?.cuts = []
            records[id]?.notRun = nil

        case .noKey:
            records[id]?.phase = machines.phoneKey == .unusable ? .withoutKey : .idle

        // The moment a machine was held back until is over, with the app in front:
        // it may be asked again, by itself. Whoever follows its agent decides what
        // that means: one whose try is owed, as the leaving cut it (`heldBack`) or it
        // was told to stand by meanwhile (`owesATry`), tries now, once; one that
        // waits for its own next try waits on. A machine that waits for the person
        // waits on, a refused login for the next return.
        case .pauseOver:
            guard let record = machines.record(id) else {
                break
            }

            return open(record, with: machines.phoneKey, isThere: isThere, onThePersonsWord: false, at: now)

        // A try that whoever made it gave up says nothing of the machine: it is
        // over, and the machine waits as it did before. Whoever asked for the
        // connection was told that there is none, and decides what to make of it.
        case .failed(.cancelled):
            let waitsFor = records[id]?.waitsFor

            records[id]?.phase = waitsFor.map(ConnectionPhase.failed) ?? .idle

        case .failed(let trouble):
            // It refused this phone's key, and has taken no login since.
            let hadRefused = records[id]?.waitsFor == .loginRefused || records[id]?.loginNotTakenAt != nil

            records[id]?.phase = .failed(trouble)
            records[id]?.failedWith = trouble
            records[id]?.waitsFor = trouble.waitsForThePerson ? trouble : nil

            // The machine was asked for a login and did not take it: it refused the
            // key, or it had refused it before and did not finish this login in time.
            // Each such login holds it back anew: whoever follows its agent tries
            // again by itself, and gets one login a minute out of it at most.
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
            records[id]?.failedWith = .noAnswer

        case .rested:
            records[id]?.phase = .resting

        case .ended(let end):
            records[id]?.phase = .failed(.ended(end))
            records[id]?.failedWith = .ended(end)

        case .notRun(let trouble):
            records[id]?.notRun = trouble

        case .ran:
            records[id]?.notRun = nil
        }

        return .nothing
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

    /// The machine is asked anew, by whoever follows its agent: what its last try
    /// came to is behind, and it is one being connected to until the next says. A
    /// trouble it keeps for the person stays what it is.
    mutating func askAnew(_ machine: Machine.ID) {
        guard let connection = records[machine], connection.waitsFor == nil else {
            return
        }

        records[machine]?.failedWith = nil

        switch connection.phase {
        case .failed, .unproven, .heldBack, .resting, .withoutKey:
            records[machine]?.phase = .idle

        case .idle, .trying, .open, .doubted:
            break
        }
    }

    /// The effect that ends the machine's connection, when it has one.
    private func end(_ machine: Machine.ID) -> [ConnectionsEffect] {
        records[machine].map { [.end(connection: $0.number)] } ?? []
    }
}
