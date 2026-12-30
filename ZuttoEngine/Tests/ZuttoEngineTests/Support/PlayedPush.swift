//
//  PlayedPush.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoPush

/// The reducer with everything around what tells the phone of its machines played, without a
/// store: the files, the keychain, the system and what is random. The server answers when the
/// test says. The others answer at once, unless the test holds them back: then each answers
/// when it is released, in the order it was asked, and what is written is written then. The
/// app can end in between.
///
/// Whatever a test does, at most one request is under way, and none leaves before what it
/// tells is kept.
struct PlayedPush {
    /// Who can be held back.
    enum Answering: CaseIterable {
        case file
        case keys
        case permission
        case token
    }

    private(set) var state = MobileState()

    /// What is kept.
    var file: Kept<PushFile> = .missing
    var keys: Kept<PushShared> = .missing
    var machines: Kept<[MachineRecord]> = .missing

    var failsToWriteFile = false
    var failsToWriteKeys = false

    /// Who does not answer at once, and what they were asked since.
    var holding: Set<Answering> = []
    private(set) var held: [PushEffect] = []

    /// What the system says the person allows, and what they answer when they are asked.
    var permission = PushPermission.notAsked
    var answer = PushPermission.allowed

    /// What Apple gives, or that it says nothing at all.
    var token: String? = "ab01"
    var saysNothing = false

    /// The phone's clock, in milliseconds.
    var now = 1_798_070_400_000

    /// The engine's time.
    var moment = ContinuousClock.now

    /// The effects since the test last looked, but for what is made.
    private(set) var effects: [PushEffect] = []

    /// Every request the server was asked, and the one it has not answered.
    private(set) var requests: [PushEffect] = []
    private(set) var asked: PushEffect?

    init(machines: [MachineRecord] = [], file: Kept<PushFile> = .missing, keys: Kept<PushShared> = .missing) {
        self.machines = .found(machines)
        self.file = file
        self.keys = keys
        state.push.app = PushApp(identifier: "com.secfolder.Zutto.debug", environment: .sandbox)
    }

    /// An app that was started and is in front.
    static func started(machines: [MachineRecord] = [], file: Kept<PushFile> = .missing, keys: Kept<PushShared> = .missing) -> PlayedPush {
        var play = PlayedPush(machines: machines, file: file, keys: keys)

        play.start()

        return play
    }

    /// One whose person turned notifications on, and whose server knows the phone.
    static func on(machines: [MachineRecord] = [.sample()]) -> PlayedPush {
        var play = started(machines: machines)

        play.send(.turn(on: true))
        play.answer(.stored(refreshAfter: 86_400))
        _ = play.look()

        return play
    }

    mutating func start() {
        send(.launched)
        comeBack()
    }

    /// Ends the app and starts it again, with what is kept.
    ///
    /// - Parameter written: Whether what was being written is there all the same.
    mutating func restart(written: Bool = false) {
        let app = state.push.app

        if written {
            for effect in held {
                _ = perform(effect)
            }
        }

        held = []
        asked = nil
        state = MobileState()
        state.push.app = app
        effects = []
        start()
    }

    mutating func leave() {
        send(.enteredBackground)
    }

    mutating func comeBack() {
        send(.becameActive(at: moment))
    }

    /// The effects since the last look.
    mutating func look() -> [PushEffect] {
        defer {
            effects = []
        }

        return effects
    }

    mutating func send(_ action: PushAction) {
        send(.push(action))
    }

    mutating func answer(_ answer: PushServerAnswer) {
        asked = nil
        send(.answered(answer, at: now))
    }

    /// Lets one of those that are held back answer the first thing it was asked.
    mutating func release(_ answering: Answering) {
        guard let index = held.firstIndex(where: { Self.answering($0) == answering }) else {
            return
        }

        for action in perform(held.remove(at: index)) {
            send(action)
        }
    }

    /// Lets everybody answer, now and from now on.
    mutating func releaseAll() {
        holding = []

        while !held.isEmpty {
            for action in perform(held.removeFirst()) {
                send(action)
            }
        }
    }

    /// Ends the wait before the next request.
    mutating func endWait() {
        if let number = state.push.pause?.number {
            send(.waited(number))
        }
    }

    mutating func send(_ action: MobileAction) {
        var waiting = [action]

        while !waiting.isEmpty {
            for effect in mobileReduce(state: &state, action: waiting.removeFirst()) {
                switch effect {
                case .machines(.readFiles):
                    waiting.append(.machines(.filesRead(machines: machines, hosts: .missing)))

                case .machines(.write(.machines(let records))):
                    machines = .found(records)
                    waiting.append(.machines(.wrote(.machines, succeeded: true)))

                case .push(let effect):
                    waiting += carryOut(effect).map(MobileAction.push)

                default:
                    break
                }
            }
        }
    }

    private mutating func carryOut(_ effect: PushEffect) -> [PushAction] {
        if case .make(let making) = effect {
            return [.made(Self.make(making))]
        }

        effects.append(effect)

        guard let answering = Self.answering(effect), holding.contains(answering) else {
            return perform(effect)
        }

        held.append(effect)

        return []
    }

    /// Who answers an effect; `nil` for one nobody does, or the server.
    private static func answering(_ effect: PushEffect) -> Answering? {
        switch effect {
        case .readFile, .writeFile: .file
        case .readKeys, .writeKeys: .keys
        case .askPermission, .lookAtPermission: .permission
        case .askForToken: .token
        case .make, .giveUpToken, .takeNoticesAway, .register, .end, .wait, .waitToEndAgain: nil
        }
    }

    private mutating func perform(_ effect: PushEffect) -> [PushAction] {
        switch effect {
        case .make, .wait, .waitToEndAgain, .takeNoticesAway, .giveUpToken:
            return []

        case .readFile:
            return [.fileRead(file)]

        case .readKeys:
            return [.keysRead(keys)]

        case .writeFile(let written):
            file = failsToWriteFile ? file : .found(written)

            return [.fileWritten(succeeded: !failsToWriteFile)]

        case .writeKeys(let written):
            keys = failsToWriteKeys ? keys : .found(written)

            return [.keysWritten(succeeded: !failsToWriteKeys)]

        case .askPermission:
            permission = permission == .notAsked ? answer : permission

            return [.permission(permission, at: now)]

        case .lookAtPermission:
            return [.permission(permission, at: now)]

        case .askForToken:
            return saysNothing ? [] : [.token(token)]

        case .register, .end:
            check(effect)
            requests.append(effect)
            asked = effect

            return []
        }
    }

    /// What holds of every request as it leaves.
    private func check(_ request: PushEffect) {
        if let asked {
            Issue.record("the server is asked \(request) before it answered \(asked)")
        }

        switch request {
        case .register(let registration, let device):
            let kept = keys.found

            #expect(kept?.device == device, "a registration that is not kept is told")
            #expect(kept?.machines.map(\.address) == registration.subscriptions.map(\.address), "addresses that are not kept are told")

            // The next run has to tell it again if this one ends before the answer.
            if !failsToWriteFile, !holding.contains(.file) {
                #expect(file.found?.on == true)
                #expect([nil, registration.mark].contains(file.found?.registered?.body), "the file says that the server knows something else")
            }

        case .end(let device):
            #expect(keys.found?.leaving.contains(device) == true, "a registration that is not known to go is ended")

        default:
            break
        }
    }

    private static func make(_ making: PushMaking) -> PushMade {
        PushMade(making, device: { PushShared.Device(id: UUID(), secret: .random()) }, address: PushSecret.random, keys: PushKeys.init)
    }
}

extension PlayedPush {
    var shared: PushShared {
        state.push.shared
    }

    /// The requests the server was asked since there were so many.
    func requests(since count: Int) -> [PushEffect] {
        Array(requests.dropFirst(count))
    }

    /// The registration that was sent last, with who sent it.
    var sent: (registration: PushRegistration, device: PushShared.Device)? {
        if case .register(let registration, let device) = requests.last {
            return (registration, device)
        }

        return nil
    }
}
