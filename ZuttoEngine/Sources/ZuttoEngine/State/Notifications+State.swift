//
//  Notifications+State.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol
internal import ZuttoPush

nonisolated extension Notifications {
    /// What the screen shows, made from the state.
    ///
    /// - Parameters:
    ///   - tellers: The name that tells, for each machine that has several.
    ///   - isDemo: Whether it is the demo's store, which sends nothing.
    init(_ state: MobileState, tellers: [Machine.ID: Machine.ID], isDemo: Bool) {
        let push = state.push

        self.init()

        isOn = push.isOn
        tellsFailed = push.states.contains(PushFile.failed)
        tellsFinished = push.states.contains(PushFile.finished)
        problem = Self.problem(push, isDemo: isDemo)
        canChange = !isDemo
        rules = NotificationRules(push.usedRules)
        hasOwnRules = push.rules != nil
        logs = push.logs.mapValues(\.log)

        // While the system lets nothing through none of them can be said to be on.
        guard isOn, problem != .denied else {
            return
        }

        machines = state.machines.saved.map { record in
            let agent = push.agents[record.id]
            let standing = Self.standing(of: record, in: state, tellers: tellers)

            return NotifyingMachine(
                id: record.id,
                name: record.name,
                state: standing,
                test: agent?.test.map(NotifyingMachine.Test.init),
                canTest: agent?.canTest == true,
                rules: Self.rules(of: record.id, thatStands: standing, in: state)
            )
        }
    }

    /// Whether a machine goes by the rules as they are now. What the app says of itself, by which
    /// it goes too, came with the rules: an agent that knows one of the two knows both.
    private static func rules(of id: Machine.ID, thatStands standing: NotifyingMachine.State, in state: MobileState) -> NotifyingMachine.Rules {
        // Also while it is not connected.
        switch standing {
        case .tooOld: return .tooOld
        case .notOn: return .notOn
        default: break
        }

        let push = state.push
        let agent = push.agents[id]

        guard state.takesChanges(id) else {
            guard let machine = push.shared.machines.first(where: { $0.machine == id.rawValue }) else {
                return .atNextConnection
            }

            let word = PushAgent.Word.tell(phone: machine.phone, address: machine.address, states: push.states, rules: push.usedRules)

            return push.told[machine.phone.uuidString].map { $0.rules == word.rulesMark } == true ? .has : .atNextConnection
        }

        if push.client.said[id]?.isRefused == true {
            return .tooOld
        }

        guard agent?.takesWhatItWasTold == true, case .tell(_, _, _, push.usedRules) = agent?.told else {
            return .hears
        }

        return .has
    }

    /// The first that holds. While they are off only what the person cannot see otherwise is
    /// said: that "off" was not kept, or that they cannot be turned on.
    private static func problem(_ push: PushState, isDemo: Bool) -> Problem? {
        if isDemo {
            return .demo
        }

        let isANewerApps = push.file.reading == .fromANewerApp || push.keys.reading == .fromANewerApp

        guard push.isOn else {
            return isANewerApps ? .appTooOld : push.couldNotBeKept ? .notKept : nil
        }

        if push.permission == .denied {
            return .denied
        }

        if push.isOffline {
            return .offline
        }

        if push.isAppleSilent {
            return .appleSilent
        }

        if push.server.isSilent {
            return .serverSilent
        }

        if push.server.stop != nil || isANewerApps {
            return .appTooOld
        }

        return push.couldNotBeKept ? .notKept : nil
    }

    /// Where a machine stands:
    ///
    /// | What its agent said to the word there is for it now | State |
    /// |---|---|
    /// | It takes it, and the last message went, or none was sent, or the server did not know the phone, which it is told then | `on` |
    /// | It takes it, and does not reach the server, has no certificates, or anything else | `serverNotReached`, `noCertificates`, `lastNotSent` |
    /// | It does not know it, or refuses | `tooOld`, `notOn` |
    /// | Nothing in this run, and an earlier run was told that it takes it | `on` |
    /// | Nothing yet, and it is connected | `turningOn` |
    /// | Nothing yet, and it is not | `atNextConnection` |
    private static func standing(of record: MachineRecord, in state: MobileState, tellers: [Machine.ID: Machine.ID]) -> NotifyingMachine.State {
        let push = state.push

        if let teller = tellers[record.id], teller != record.id, let other = state.machines.record(teller) {
            return .sameAs(name: other.name)
        }

        guard let machine = push.shared.machines.first(where: { $0.machine == record.id.rawValue }) else {
            return push.shared.machines.count >= PushState.limit ? .notOn(said: nil) : .turningOn
        }

        let word = PushAgent.Word.tell(phone: machine.phone, address: machine.address, states: push.states, rules: push.usedRules)

        if let answered = push.agents[record.id]?.answered, answered.word.phone == word.phone {
            switch answered.answer {
            case .isTooOld:
                return .tooOld

            case .refuses(let said):
                return .notOn(said: said)

            // While it is connected it is about to hear what is new. Otherwise it does not know,
            // and would not tell of what the person wants since.
            case .takes(let last):
                if answered.word.tellsTheSame(as: word) || state.takesChanges(record.id) {
                    return Self.standing(afterLast: last)
                }
            }
        }

        if push.told[machine.phone.uuidString]?.mark == word.mark {
            return .on
        }

        return state.takesChanges(record.id) ? .turningOn : .atNextConnection
    }

    private static func standing(afterLast result: String?) -> NotifyingMachine.State {
        switch result {
        case nil, MobileState.sent, MobileState.unknownAddress: .on
        case MobileState.unreachable: .serverNotReached
        case MobileState.noCertificates: .noCertificates
        default: .lastNotSent
        }
    }
}

nonisolated extension NotifyingMachine.Test {
    init(_ test: PushTest) {
        self = switch test.stage {
        case .asked: .sending
        case .sent: .sent
        case .arrived: .arrived
        case .isLate: .late
        case .failed(_, let said): .notSent(said: said)
        }
    }
}
