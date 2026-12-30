//
//  PushOrderTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoPush

/// What becomes of a phone's registration when the answers come late or in another order, and
/// when the app ends in between.
struct PushOrderTests {
    private static let one = MachineRecord.sample(1)
    private static let two = MachineRecord.sample(2, name: "Attic", host: "attic.example")

    // MARK: Apple's token

    /// Turned off, the app gave its registration up, so the token that was asked for before
    /// is none any more: taken, it would keep Apple from being asked again, and nothing that
    /// is sent to it would ever arrive.
    @Test func aTokenFromBeforeItWasTurnedOffIsNotTaken() {
        var play = PlayedPush.started(machines: [Self.one])

        play.holding = [.token]
        play.send(.turn(on: true))
        play.send(.turn(on: false))

        play.holding = [.token, .permission]
        play.send(.turn(on: true))
        play.release(.token)

        #expect(play.state.push.token == nil)

        play.releaseAll()

        #expect(play.effects.filter { $0 == .askForToken }.count == 2)
        #expect(play.state.push.token == "ab01")

        play.answer(.ended)
        #expect(play.sent?.device == play.shared.device)
    }

    /// Apple may give another one by itself, which is taken.
    @Test func aTokenThatApplesChangesIsTaken() {
        var play = PlayedPush.on()

        play.send(.token("cd02"))
        #expect(play.state.push.token == "cd02")

        play.send(.turn(on: false))
        play.send(.token("ef03"))
        #expect(play.state.push.token == nil)
    }

    // MARK: The keychain

    /// Nothing is told and nothing is on before the keychain said that it has the keys.
    @Test func theServerHearsNothingBeforeTheKeysAreKept() {
        var play = PlayedPush.started(machines: [Self.one])

        play.holding = [.keys]
        play.send(.turn(on: true))

        #expect(play.file == .missing)
        #expect(!play.effects.contains(.askForToken))
        #expect(play.requests.isEmpty)

        // What changes meanwhile is written behind it, whole.
        play.send(.machines(.add(Self.two.id, .sample("Attic", host: "attic.example"))))
        play.send(.machines(.save(Self.two.id)))
        #expect(play.held.count == 1)

        play.release(.keys)
        #expect(play.keys.found?.machines.count == 1)
        #expect(play.requests.isEmpty)

        play.release(.keys)
        #expect(play.keys.found?.machines.count == 2)
        #expect(play.file.found?.on == true)
        #expect(play.requests.count == 1)
    }

    /// The app ends while the keychain is written: either there is nothing, or a
    /// registration without an "on", which the server never heard of and is told to end.
    @Test(arguments: [true, false])
    func anAppThatEndsBeforeItIsOnIsOff(written: Bool) {
        var play = PlayedPush.started(machines: [Self.one])

        play.holding = [.keys]
        play.send(.turn(on: true))
        play.holding = []
        play.restart(written: written)

        #expect(!play.state.push.isOn)
        #expect(play.shared.device == nil)
        #expect(play.shared.leaving.count == (written ? 1 : 0))
        #expect(play.requests.count == (written ? 1 : 0))
    }

    /// The list says the other address, and the app ends before the other keys are kept.
    @Test func anEditIsNotLostWithTheKeysThatWereBeingWritten() {
        var play = PlayedPush.on()
        let before = play.shared.machines[0]

        play.holding = [.keys]
        play.send(.machines(.change(Self.one.id, to: .sample(host: "other.example"))))
        #expect(play.machines.found?.first?.host == "other.example")

        play.holding = []
        play.restart()

        #expect(play.keys.found?.machines.count == 1)
        #expect(play.keys.found?.machines[0].phone != before.phone)
        #expect(play.keys.found?.machines[0].key != before.key)
        #expect(play.requests.count == 2)
    }

    // MARK: The answer that does not come

    /// The server was told of two machines, or was not. The next run has one again, as the
    /// server knew before, and has to say so.
    @Test func whatWasToldAsTheAppEndedIsToldAgain() throws {
        var play = PlayedPush.on()

        play.send(.machines(.add(Self.two.id, .sample("Attic", host: "attic.example"))))
        play.send(.machines(.save(Self.two.id)))
        #expect(try #require(play.sent).registration.subscriptions.count == 2)
        #expect(play.file.found?.registered == nil)

        play.machines = .found([Self.one])
        play.restart()

        #expect(play.requests.count == 3)
        #expect(try #require(play.sent).registration.subscriptions.map(\.id) == play.shared.machines.map(\.phone))
        #expect(play.shared.machines.count == 1)
    }

    /// In the same run, too.
    @Test func whatWasToldWithoutAnAnswerIsToldAgainWhenItIsAsBefore() throws {
        var play = PlayedPush.on()

        play.send(.machines(.add(Self.two.id, .sample("Attic", host: "attic.example"))))
        play.send(.machines(.save(Self.two.id)))
        play.send(.machines(.remove(Self.two.id)))
        play.answer(.noAnswer)
        play.endWait()

        #expect(play.requests.count == 3)
        #expect(try #require(play.sent).registration.subscriptions.count == 1)
    }

    /// The daily word says nothing new, so what the file says stays true.
    @Test func theDailyWordLeavesTheFileAsItIs() {
        var play = PlayedPush.on()
        let file = play.file

        play.now += 86_400_000
        play.comeBack()

        #expect(play.requests.count == 2)
        #expect(play.file == file)
    }

    @Test func theDailyWordIsSaidOnceThoughTheAppComesBackBeforeItsAnswer() {
        var play = PlayedPush.on()

        play.now += 86_400_000
        play.comeBack()
        play.leave()
        play.comeBack()
        #expect(play.requests.count == 2)

        play.answer(.stored(refreshAfter: 86_400))
        #expect(play.requests.count == 2)

        play.comeBack()
        #expect(play.requests.count == 2)
    }

    @Test func aMachinesWordWhileTheServerIsBeingToldAsksForNoSecondOne() {
        var play = PlayedPush.on()

        play.now += 86_400_000
        play.comeBack()
        play.send(.unknownAddress(Self.one.id, at: 7, now: play.moment))
        play.answer(.stored(refreshAfter: 86_400))

        #expect(play.requests.count == 2)
    }

    // MARK: "Off" sticks

    /// The keychain hands nothing out, or not yet: "off" is written all the same.
    @Test(arguments: [true, false])
    func offIsWrittenWithoutTheKeys(isClosed: Bool) {
        var play = PlayedPush.on()
        let keys = play.keys

        if isClosed {
            play.keys = .closed
        } else {
            play.holding = [.keys]
        }

        play.restart()
        play.send(.turn(on: false))

        #expect(play.file == .found(PushFile()))

        // The keys are there at the next start, and what they stand for is ended.
        play.keys = keys
        play.holding = []
        play.restart()

        #expect(!play.state.push.isOn)
        #expect(play.shared.device == nil)
        #expect(play.requests.last == keys.found?.device.map(PushEffect.end))
    }

    /// A full disk: the file still says "on". The state says that this was not kept, and the
    /// next start goes by the keychain, which has no registration any more.
    @Test func offSticksThoughTheFileCannotBeWritten() {
        var play = PlayedPush.on()

        play.failsToWriteFile = true
        play.send(.turn(on: false))

        #expect(play.state.push.couldNotBeKept)
        #expect(play.file.found?.on == true)
        #expect(play.keys.found?.device == nil)

        play.restart()
        #expect(!play.state.push.isOn)
        #expect(play.state.push.couldNotBeKept)
        #expect(!play.effects.contains(.askForToken))

        play.failsToWriteFile = false
        play.comeBack()
        #expect(play.file == .found(PushFile()))
        #expect(!play.state.push.couldNotBeKept)
    }

    // MARK: Any order

    /// Things happen in any order, answers are late or lost and the app ends anywhere. Once
    /// all is quiet the server knows this phone as it is, or not at all, and nothing else of it.
    @Test(arguments: 0..<150)
    func whateverHappensTheServerKnowsThePhoneAsItIs(seed: UInt64) throws {
        let late = [PlayedPush.Answering.keys, .permission, .token]
        var random = Seeded(state: seed)
        var play = PlayedPush.started(machines: [Self.one])
        var server: [UUID: PushRegistration] = [:]
        var wantsIt = false
        var made = 1

        /// The request that is under way arrives.
        func arrive() -> PushServerAnswer {
            switch play.asked {
            case .register(let registration, let device):
                server[device.id] = registration

                return .stored(refreshAfter: 86_400)

            case .end(let device):
                server[device.id] = nil

                return .ended

            default:
                return .noAnswer
            }
        }

        for _ in 0..<40 {
            let saved = play.state.machines.saved

            switch Int.random(in: 0..<17, using: &random) {
            case 0, 1:
                play.send(.turn(on: true))
                wantsIt = play.state.push.isOn

            case 2:
                play.send(.turn(on: false))
                wantsIt = play.state.push.isOn

            case 3:
                if saved.count < 4 {
                    made += 1
                    play.send(.machines(.add(Bench.machineID(made), .sample("Machine \(made)", host: "\(made).example"))))
                    play.send(.machines(.save(Bench.machineID(made))))
                }

            case 4:
                if let one = saved.randomElement(using: &random) {
                    play.send(.machines(.remove(one.id)))
                }

            case 5:
                if let one = saved.randomElement(using: &random) {
                    play.send(.machines(.change(one.id, to: .sample(one.name, host: "\(one.name.suffix(1))-\(Int.random(in: 0..<3, using: &random)).example"))))
                }

            case 6: play.leave()
            case 7: play.comeBack()
            case 8: play.send(.networkChanged(at: play.moment))
            case 9: play.permission = play.permission == .allowed ? .denied : .allowed
            case 10: play.token = play.token == "ab01" ? "cd02" : "ab01"
            case 11: play.now += 50_000_000
            case 12: play.holding = Set(late.filter { _ in Bool.random(using: &random) })
            case 13: play.release(late.randomElement(using: &random)!)

            case 14:
                if play.asked != nil {
                    let answer = arrive()

                    play.answer(Bool.random(using: &random) ? answer : .noAnswer)
                }

            case 15:
                if play.asked != nil {
                    play.answer(.noAnswer)
                }

            default:
                if Bool.random(using: &random) {
                    _ = arrive()
                }

                play.restart(written: Bool.random(using: &random))

                // The file is written at once, so "off" is never lost. "On" may be, as long as
                // the keys were not kept.
                #expect(wantsIt || !play.state.push.isOn)
                wantsIt = play.state.push.isOn
            }
        }

        // Everybody is well, and answers.
        play.permission = .allowed
        play.releaseAll()
        play.comeBack()

        var steps = 0

        while steps < 60 {
            steps += 1

            if play.asked != nil {
                play.answer(arrive())
            } else if play.state.push.server.pause != nil {
                play.endWait()
            } else if let device = play.state.push.server.endingAgain.first {
                play.send(.endAgain(device))
            } else {
                break
            }
        }

        let push = play.state.push

        #expect(steps < 60, "it does not come to an end")
        #expect(push.isOn == wantsIt)
        #expect(push.server.stop == nil)
        #expect(play.keys.found ?? PushShared() == push.shared)
        #expect((play.file.found ?? PushFile()).on == wantsIt)
        #expect(push.shared.leaving.isEmpty)

        guard wantsIt else {
            #expect(server.isEmpty)
            #expect(push.shared == PushShared())

            return
        }

        let device = try #require(push.shared.device)
        let token = try #require(push.token)
        let machines = play.state.machines.saved

        #expect(server == [device.id: PushRegistration(app: push.app, token: token, machines: push.shared.machines)])
        #expect(push.shared.machines.map(\.machine) == machines.map(\.id.rawValue))
        #expect(push.shared.machines.map(\.name) == machines.map(\.name))

        for (machine, record) in zip(push.shared.machines, machines) {
            #expect(machine.reached == record.login.mark(for: machine.phone))
        }
    }

    /// The same numbers for the same seed (SplitMix64).
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15

            var value = state

            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB

            return value ^ (value >> 31)
        }
    }
}
