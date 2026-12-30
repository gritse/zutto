//
//  PlayedPush.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoEngine
import ZuttoPush

/// The reducer with everything around what tells the phone of its machines played, at once
/// and without a store: the files, the keychain, the system and what is random. The server
/// answers when the test says.
struct PlayedPush {
    private(set) var state = MobileState()

    /// What is kept.
    var file: Kept<PushFile> = .missing
    var keys: Kept<PushShared> = .missing
    var machines: Kept<[MachineRecord]> = .missing

    var failsToWriteFile = false
    var failsToWriteKeys = false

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

    /// Every request the server was asked.
    private(set) var requests: [PushEffect] = []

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
    mutating func restart() {
        let app = state.push.app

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
        send(.answered(answer, at: now))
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
                case .push(let effect): waiting += carryOut(effect).map(MobileAction.push)
                default: break
                }
            }
        }
    }

    private mutating func carryOut(_ effect: PushEffect) -> [PushAction] {
        if case .make(let making) = effect {
            return [.made(Self.make(making))]
        }

        effects.append(effect)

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
            requests.append(effect)

            return []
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
