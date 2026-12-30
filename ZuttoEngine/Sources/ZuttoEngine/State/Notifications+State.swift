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
    /// - Parameter isDemo: Whether it is the demo's store, which sends nothing.
    init(_ state: MobileState, sameAs: [Machine.ID: Machine.ID], isDemo: Bool) {
        let push = state.push

        self.init()

        isOn = push.isOn
        tellsFailed = push.states.contains(PushFile.failed)
        tellsFinished = push.states.contains(PushFile.finished)
        problem = Self.problem(push, isDemo: isDemo)
        canChange = !isDemo

        guard isOn else {
            return
        }

        machines = state.machines.saved.map { record in
            let agent = push.agents[record.id]

            return NotifyingMachine(
                id: record.id,
                name: record.name,
                state: Self.standing(of: record, in: state, sameAs: sameAs),
                test: agent?.test.map(NotifyingMachine.Test.init),
                canTest: agent?.canTest == true
            )
        }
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
    private static func standing(of record: MachineRecord, in state: MobileState, sameAs: [Machine.ID: Machine.ID]) -> NotifyingMachine.State {
        let push = state.push

        if let first = sameAs[record.id].flatMap(state.machines.record) {
            return .sameAs(name: first.name)
        }

        guard let machine = push.shared.machines.first(where: { $0.machine == record.id.rawValue }) else {
            return push.shared.machines.count >= PushState.limit ? .notOn(said: nil) : .turningOn
        }

        let word = PushAgent.Word.tell(phone: machine.phone, address: machine.address, states: push.states)

        if let answered = push.agents[record.id]?.answered, answered.word.phone == word.phone {
            switch answered.answer {
            case .takes(let last): return Self.standing(afterLast: last)
            case .isTooOld: return .tooOld
            case .refuses(let said): return .notOn(said: said)
            }
        }

        if push.told[machine.phone.uuidString] == word.mark {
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
