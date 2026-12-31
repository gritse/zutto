//
//  PushState+Following.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

// What is to be done, by what the state says and nothing else.

nonisolated extension PushState {
    /// Reads what is kept, as the store is made.
    mutating func read() -> [PushEffect] {
        var effects: [PushEffect] = []

        if file.reading == .awaited {
            file.reading = .underWay
            effects.append(.readFile)
        }

        if keys.reading == .awaited {
            keys.reading = .underWay
            effects.append(.readKeys)
        }

        return effects
    }

    /// The app is in front: what failed or was not handed out before is tried again, and
    /// the person may have changed in the system's Settings what they allow.
    mutating func arrive() -> [PushEffect] {
        file.hasFailed = false
        keys.hasFailed = false
        isPermissionStale = true
        numbers = nil
        tryAgainNow()

        return read()
    }

    /// The app is left: the number on its icon is said once more, as a message that came
    /// while it was in front may have said an older one. And nobody sees any more whether a
    /// message that was asked for arrives.
    mutating func leave() {
        numbers = nil
        stopWaitingForToken()

        for machine in agents.keys where agents[machine]?.test?.isRunning == true {
            agents[machine]?.test = nil
        }
    }

    /// The network is another one, or the app is back: whoever was not reached may be now.
    mutating func tryAgainNow() {
        server.failures = 0

        if token == nil {
            hasAskedForToken = false
            tokenFailures = 0
        }

        if server.pause?.isTheServers == false {
            server.pause = nil
        }
    }

    /// Whatever there is to do now, after any action.
    ///
    /// - Parameters:
    ///   - machines: The saved machines, or `nil` while their list was not read: one that
    ///     cannot be read has no machine either, and would have every key thrown away.
    ///   - isThere: Whether the app is in front. Nothing is asked of anybody while it is not.
    mutating func follow(_ machines: [MachineRecord]?, isThere: Bool) -> [PushEffect] {
        guard file.reading == .done, !isMaking else {
            return []
        }

        // "Off" is written also while the keys are not handed out, or are a newer app's.
        guard keys.reading == .done else {
            return isOn ? [] : keepFile()
        }

        // A registration nobody is known to want: the app was deleted and is here again, or
        // it ended between the two writings.
        if !isOn, shared.device != nil {
            endRegistration()
        }

        if isOn, let machines {
            let making = follow(machines)

            guard making.isNothing else {
                isMaking = true

                return [.make(making)]
            }
        }

        // What is told decides on what the file says, and the file is written before the
        // request leaves.
        let asking = isThere ? ask() : []
        let telling = isThere ? tell(isListKnown: machines != nil) : []

        return keepFile() + keepKeys() + asking + telling + (machines == nil ? [] : count())
    }

    /// Has the machines that are saved be the ones there are keys for, and no others: the
    /// first ones, as many as the server takes.
    ///
    /// - Returns: What has to be made for that.
    private mutating func follow(_ records: [MachineRecord]) -> PushMaking {
        var making = PushMaking()
        var machines: [PushShared.Machine] = []
        var logins: [Machine.ID: MachineRecord.Login] = [:]

        for record in records.prefix(Self.limit) {
            // Reached otherwise, it may be another computer, also when it was edited in a run
            // that ended before its new keys were kept.
            guard var machine = shared.machines.first(where: { $0.machine == record.id.rawValue }),
                  self.logins[record.id] == record.login || machine.reached == record.login.mark(for: machine.phone) else {
                making.machines.append(record)

                continue
            }

            machine.name = record.name
            machines.append(machine)
            logins[record.id] = record.login
        }

        self.logins = logins
        shared.machines = machines
        making.device = shared.device == nil

        // An address belongs to the registration it was first used with.
        if making.device || needsAddresses {
            making.addresses = machines.map { Machine.ID(rawValue: $0.machine) }
        }

        return making
    }

    /// Takes what was made. The machines are put in order at the next `follow`.
    mutating func take(_ made: PushMade) {
        if let device = made.device {
            shared.device = device
            registered = nil
            server.stored = nil
        }

        for (id, address) in made.addresses {
            if let index = shared.machines.firstIndex(where: { $0.machine == id.rawValue }) {
                shared.machines[index].address = address

                // Its agent has the address from before, which the server does not know.
                told[shared.machines[index].phone.uuidString] = nil
            }
        }

        shared.machines += made.machines
        needsAddresses = false
    }

    /// Writes what the file is to say, if it does not. "On" is written only once there are
    /// keys: if the app ends between the two, a registration without an "on" is ended at the
    /// next start, and nothing is on without keys. "Off" is written before the keys go.
    private mutating func keepFile() -> [PushEffect] {
        let phones = Set(shared.machines.map(\.phone.uuidString))

        told = told.filter { phones.contains($0.key) }

        let said = PushFile(on: isOn, states: states, rules: rules, registered: registered, told: told.isEmpty ? nil : told)

        guard !isOn || (areKeysKept && shared.device != nil), file.write(said) else {
            return []
        }

        return [.writeFile(said)]
    }

    /// Writes the keys, if others are kept; while it is on, never without a registration,
    /// which would say that it is off.
    private mutating func keepKeys() -> [PushEffect] {
        guard !isOn || shared.device != nil, keys.write(shared) else {
            return []
        }

        return [.writeKeys(shared)]
    }

    /// Has the number on the icon be what the app knows. Turned off, there is none.
    private mutating func count() -> [PushEffect] {
        var now = PushNumbers()

        if isOn {
            now.phones = shared.machines.map(\.phone)

            for machine in shared.machines {
                now.known[machine.phone] = counted[Machine.ID(rawValue: machine.machine)]
            }
        }

        guard now != numbers else {
            return []
        }

        numbers = now

        return [.count(now)]
    }

    /// Asks the system what the person allows, and Apple for the token.
    private mutating func ask() -> [PushEffect] {
        guard isOn, asking == nil else {
            return []
        }

        if isPermissionStale || permission == nil {
            isPermissionStale = false
            asking = .system

            return [.lookAtPermission]
        }

        guard permission == .allowed, token == nil, !hasAskedForToken, areKeysKept else {
            return []
        }

        hasAskedForToken = true
        tokensAsked += 1

        return [.askForToken, .waitForToken(tokensAsked, Self.tokenWaits[min(tokenFailures, Self.tokenWaits.count - 1)])]
    }

    /// Tells the server what it does not know yet, one thing at a time: first who this phone
    /// is, then which registration it is no more.
    private mutating func tell(isListKnown: Bool) -> [PushEffect] {
        guard server.request == nil, server.pause == nil, areKeysKept else {
            return []
        }

        if isOn, isListKnown, permission == .allowed, server.stop == nil, let token, let device = shared.device {
            let registration = PushRegistration(app: app, token: token, machines: shared.machines)

            let isKnown = registration == server.stored || registration.mark == registered?.body

            if server.isOwed || !isKnown {
                // If the app ends before the answer, nobody knows which of the two the server
                // has: the next run tells it again.
                if !isKnown {
                    registered = nil
                    server.stored = nil
                }

                server.isOwed = false
                server.request = .register(registration, device)

                return [.register(registration, device)]
            }

            server.stored = registration
        }

        guard let device = shared.leaving.first(where: { !server.givenUp.contains($0.id) && !server.endingAgain.contains($0.id) }) else {
            return []
        }

        server.request = .end(device)

        return [.end(device)]
    }
}
