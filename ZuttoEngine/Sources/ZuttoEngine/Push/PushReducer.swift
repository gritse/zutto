//
//  PushReducer.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

/// Applies an action to what tells this phone of its machines. What has to be done for it is
/// mostly not decided here but in `PushState.follow`, which runs after every action.
nonisolated func pushReduce(push: inout PushState, action: PushAction) -> [PushEffect] {
    switch action {
    case .fileRead(let file):
        push.file.reading = .done

        switch file {
        case .found(let file):
            push.file.value = file
            push.isOn = file.on
            push.states = file.states
            push.rules = file.rules
            push.registered = file.registered
            push.told = file.told ?? [:]
            push.isPermissionStale = true

        // As if it said that nobody is to be told: nothing is written for it.
        case .missing:
            push.file.value = PushFile()

        case .closed:
            push.file.reading = .awaited

        case .unreadable(let isFromANewerApp):
            push.file.reading = isFromANewerApp ? .fromANewerApp : .done
        }

    case .keysRead(let keys):
        push.keys.reading = .done

        switch keys {
        case .found(let shared):
            push.keys.value = shared
            push.shared = shared

            // Whoever turned it on before this was read gets another registration, as one
            // that was turned off does.
            if push.file.reading == .done, push.file.value?.on != true {
                push.endRegistration()
            }

            // The file says "on" only behind a registration that is kept, so without one it
            // was turned off by somebody whose word the file did not take, as on a full disk.
            if push.file.value?.on == true, shared.device == nil {
                push.isOn = false
                push.endRegistration()
            }

        case .missing:
            push.keys.value = PushShared()

        case .closed:
            push.keys.reading = .awaited

        // Broken, it is as good as none, and is written over.
        case .unreadable(let isFromANewerApp):
            push.keys.reading = isFromANewerApp ? .fromANewerApp : .done
        }

    case .fileWritten(let succeeded):
        push.file.wrote(succeeded: succeeded)

    case .keysWritten(let succeeded):
        push.keys.wrote(succeeded: succeeded)

    case .turn(on: true):
        guard !push.isOn, push.file.reading == .done, push.keys.reading != .fromANewerApp else {
            break
        }

        push.isOn = true
        push.server.stop = nil
        push.server.failures = 0
        push.server.wrongSecrets = 0
        push.server.takenAddresses = 0
        push.asking = .person
        push.isPermissionStale = false

        return [.askPermission]

    // What the person sees stops at once: the token given up, nothing that is sent is shown,
    // whatever the server knows. Telling it can wait for a network.
    case .turn(on: false):
        guard push.isOn else {
            break
        }

        push.isOn = false
        push.endRegistration()
        push.token = nil
        push.hasAskedForToken = false
        push.isAppleSilent = false
        push.stopWaitingForToken()
        push.server.unknown = [:]

        return [.giveUpToken, .takeNoticesAway]

    case .tell(let states):
        push.states = states

    case .rules(let rules):
        push.rules = rules

    case .readLog(let machine):
        push.logs[machine] = PushLogAsked(log: NotificationLog(state: .loading, lines: push.logs[machine]?.log.lines ?? []))

    case .leftLog(let machine):
        push.logs[machine]?.isShown = false

    case .permission(let permission, let now):
        let asked = push.asking
        let before = push.permission

        push.asking = nil
        push.permission = permission

        guard push.isOn else {
            break
        }

        // Their agents have forgotten this phone by now.
        push.told = push.told.filter { now - $0.value.at < PushState.toldLimit }

        if push.registered?.isOver(at: now) == true {
            push.oweAnother()
        }

        // Allowed again: nobody told the server meanwhile, and Apple may give another token.
        if permission == .allowed, before == .denied {
            push.oweAnother()
            push.token = nil
            push.hasAskedForToken = false
        }

        // The app ended while the person was being asked.
        if permission == .notAsked, asked == .system {
            push.asking = .person

            return [.askPermission]
        }

    // Only one that is asked for: the answer to a question from before it was turned off can
    // come late, and is given up already. Taken, it would keep Apple from being asked again.
    case .token(let token):
        guard push.isOn, push.hasAskedForToken else {
            break
        }

        // An app that has a token already is reached by that one.
        push.isAppleSilent = token == nil && push.token == nil

        if let token {
            push.token = token
            push.stopWaitingForToken()
        }

    // Without a network Apple says nothing at all, and neither where something keeps the phone
    // from it. A refusal is tried again at the same time.
    case .tokenWaited(let number):
        if push.isOn, push.token == nil, number == push.tokensAsked {
            push.isAppleSilent = true
            push.tokenFailures += 1
            push.hasAskedForToken = false
        }

    case .made(let made):
        push.isMaking = false

        if push.isOn {
            push.take(made)
        }

    case .offline(let isOffline):
        push.isOffline = isOffline

    case .counted(let counted):
        push.counted = counted

    // To the day, so that a machine that is connected often does not have the file written
    // each time.
    case .told(let phone, let mark, let rules, let now):
        let rules = push.knowsNoRules(phone) ? nil : rules

        guard push.isOn else {
            break
        }

        if let before = push.told[phone.uuidString], before.mark == mark, before.rules == rules, 0..<PushFile.Told.step ~= now - before.at {
            break
        }

        push.told[phone.uuidString] = PushFile.Told(at: now, mark: mark, rules: rules)

    case .tapped(let tap):
        if tap != push.taps.last {
            push.taps.last = tap
            push.taps.tap = tap
        }

    case .speak(let number):
        return push.client.speakAgain(after: number)

    case .looked(let number):
        push.client.looked(after: number)

    case .covered(let isCovered):
        push.taps.isUnderASheet = isCovered

    // Not one that was tapped meanwhile, and is still to be found out.
    case .showedTarget:
        if push.taps.target != .awaited {
            push.taps.target = nil
        }

    // Only one the agent took this phone's word for, and one at a time: a second one on one
    // connection is refused.
    case .test(let machine):
        guard var agent = push.agents[machine], agent.canTest else {
            break
        }

        push.tests += 1
        agent.test = PushTest(number: push.tests)
        push.agents[machine] = agent

    // It may come before the agent says that it is on its way.
    case .testArrived(let machine):
        if push.agents[machine]?.test != nil {
            push.agents[machine]?.test?.stage = .arrived
        }

    case .testOver(let machine, let number):
        if let test = push.agents[machine]?.test, test.number == number, test.stage == .sent {
            push.agents[machine]?.test?.stage = .isLate
        }

    case .answered(let answer, let now):
        guard let request = push.server.request else {
            break
        }

        push.server.request = nil

        switch request {
        case .register(let registration, let device): return push.take(answer, to: registration, as: device, at: now)
        case .end(let device): return push.take(answer, toEnding: device)
        }

    case .waited(let number):
        if push.server.pause?.number == number {
            push.server.pause = nil
        }

    case .endAgain(let device):
        push.server.endingAgain.remove(device)

    case .unknownAddress(let machine, let at, let now):
        guard push.isOn, push.server.unknown[machine] != at else {
            break
        }

        // One that comes too soon is not noted, so that it counts when it is said again.
        if let healed = push.server.healed, now - healed < PushState.healsAfter {
            break
        }

        push.server.unknown[machine] = at
        push.server.healed = now
        push.oweAnother()
        push.token = nil
        push.hasAskedForToken = false
    }

    return []
}
