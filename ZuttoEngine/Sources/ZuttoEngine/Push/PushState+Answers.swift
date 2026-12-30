//
//  PushState+Answers.swift
//  ZuttoEngine
//

internal import ZuttoPush

// What the server's answers come to:
//
// | Answer | To a registration | To the end of one |
// |---|---|---|
// | `stored` | Noted, with the time | As `mistake` |
// | `ended` | As `noAnswer` | Forgotten |
// | `wrongSecret` | Another registration, with other addresses; the second time in a row nothing more in this run | Forgotten: it is none of this phone's |
// | `addressTaken` | Other addresses, as the server does not say which one it is; the second time in a row as `wrongSecret`, and the old registration is ended | As `mistake` |
// | `mistake` | Nothing more in this run | Left for the next run |
// | `tooMany` | Again after the server's time | The same |
// | `unavailable`, `noAnswer` | Again after a wait that grows, or at once when the network changes or the app is back | The same |

nonisolated extension PushState {
    /// Has the registration be one that is to be ended, with everything that belongs to it.
    mutating func endRegistration() {
        if let device = shared.device {
            shared.leaving.append(device)
        }

        shared.device = nil
        shared.machines = []
        logins = [:]
        registered = nil
        server.stored = nil
        server.isOwed = false
        needsAddresses = false
        told = [:]
        counted = [:]
        server.isSilent = false
    }

    mutating func take(_ answer: PushServerAnswer, to registration: PushRegistration, as device: PushShared.Device, at now: Int) -> [PushEffect] {
        // Nothing ends here: whoever said so was not the server.
        let answer = answer == .ended ? .noAnswer : answer

        if answer == .noAnswer {
            server.unanswered.insert(device.id)
        } else {
            server.unanswered.remove(device.id)
        }

        note(answer)

        // It was turned off meanwhile, and is ended next, or after the wait.
        guard isOn, shared.device == device else {
            return wait(after: answer)
        }

        switch answer {
        case .stored(let refreshAfter):
            server.failures = 0
            server.wrongSecrets = 0
            server.takenAddresses = 0
            server.stored = registration
            registered = PushFile.Registered(at: now, body: registration.mark, refreshAfter: refreshAfter)

        case .wrongSecret:
            beginAnew(insteadOf: nil)

        case .addressTaken:
            server.takenAddresses += 1

            if server.takenAddresses == 1 {
                needsAddresses = true
            } else {
                beginAnew(insteadOf: device)
            }

        case .mistake:
            server.stop = .appIsTooOld

        case .tooMany, .unavailable, .noAnswer, .ended:
            server.isOwed = true
        }

        return wait(after: answer)
    }

    /// Whether the server says anything of use, which the person is told while it does not.
    private mutating func note(_ answer: PushServerAnswer) {
        switch answer {
        case .noAnswer, .unavailable, .tooMany: server.isSilent = true
        case .stored, .ended, .wrongSecret, .addressTaken, .mistake: server.isSilent = false
        }
    }

    mutating func take(_ answer: PushServerAnswer, toEnding device: PushShared.Device) -> [PushEffect] {
        note(answer)

        switch answer {
        case .ended:
            server.failures = 0

            // Its last registration may still be on its way, and would make it anew.
            if server.unanswered.remove(device.id) != nil {
                server.endingAgain.insert(device.id)

                return [.waitToEndAgain(device.id, Self.endsAgainAfter)]
            }

            shared.leaving.removeAll { $0 == device }

        case .wrongSecret:
            server.unanswered.remove(device.id)
            shared.leaving.removeAll { $0 == device }

        case .stored, .addressTaken, .mistake:
            server.givenUp.insert(device.id)

        case .tooMany, .unavailable, .noAnswer:
            break
        }

        return wait(after: answer)
    }

    /// Lets go of a registration the server does not take, for another one, once.
    ///
    /// - Parameter device: The registration, when it may be this phone's and is to be ended.
    private mutating func beginAnew(insteadOf device: PushShared.Device?) {
        server.wrongSecrets += 1

        guard server.wrongSecrets == 1 else {
            server.stop = .refused

            return
        }

        if let device {
            shared.leaving.append(device)
        }

        shared.device = nil
        registered = nil
        server.stored = nil
    }

    /// Waits before the next request, where the answer says so.
    private mutating func wait(after answer: PushServerAnswer) -> [PushEffect] {
        switch answer {
        case .tooMany(let seconds):
            return [wait(.seconds(seconds), isTheServers: true)]

        case .unavailable(let seconds):
            return [wait(max(nextWait(), .seconds(seconds ?? 0)), isTheServers: false)]

        case .noAnswer:
            return [wait(nextWait(), isTheServers: false)]

        case .stored, .ended, .wrongSecret, .addressTaken, .mistake:
            return []
        }
    }

    private mutating func nextWait() -> Duration {
        server.failures += 1

        return Self.waits[min(server.failures, Self.waits.count) - 1]
    }

    private mutating func wait(_ time: Duration, isTheServers: Bool) -> PushEffect {
        server.pauses += 1
        server.pause = PushServerState.Pause(number: server.pauses, isTheServers: isTheServers)

        return .wait(server.pauses, time)
    }
}
