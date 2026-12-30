//
//  PushReducerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoPush

/// What becomes of a phone's registration: whatever happens to the app, to the machines, to
/// what the person wants and allows. Everything but the server answers by itself.
struct PushReducerTests {
    private static let one = MachineRecord.sample(1)
    private static let two = MachineRecord.sample(2, name: "Attic", host: "attic.example")

    private static func isRequest(_ effect: PushEffect) -> Bool {
        switch effect {
        case .register, .end: true
        default: false
        }
    }

    // MARK: Before anybody wants to be told

    /// Nobody is asked, nothing is written, and the server hears nothing.
    @Test func aFirstStartOnlyReads() {
        var play = PlayedPush.started(machines: [Self.one])

        #expect(play.look() == [.readFile, .readKeys])

        play.leave()
        play.comeBack()
        play.send(.networkChanged(at: play.moment))
        play.send(.machines(.remove(Self.one.id)))

        #expect(play.look().isEmpty)
        #expect(play.shared == PushShared())
    }

    // MARK: Turned on

    @Test func turnedOnThePersonIsAskedTheKeysAreKeptAndTheServerIsTold() throws {
        var play = PlayedPush.started(machines: [Self.one, Self.two])

        _ = play.look()
        play.send(.turn(on: true))

        let effects = play.look()
        let sent = try #require(play.sent)

        // The keys are kept before the file says "on", and both before Apple is asked.
        #expect(effects == [
            .askPermission,
            .writeKeys(play.shared),
            .writeFile(PushFile(on: true)),
            .askForToken,
            .register(sent.registration, sent.device),
        ])
        #expect(play.shared.device == sent.device)
        #expect(play.shared.machines.map(\.name) == ["Workshop", "Attic"])
        #expect(sent.registration.target == "ab01")
        #expect(sent.registration.app == "com.secfolder.Zutto.debug")
        #expect(sent.registration.environment == "sandbox")
        #expect(sent.registration.subscriptions == play.shared.machines.map { PushRegistration.Subscription(id: $0.phone, address: $0.address) })

        play.answer(.stored(refreshAfter: 86_400))

        let file = PushFile(on: true, registered: PushFile.Registered(at: play.now, body: sent.registration.mark, refreshAfter: 86_400))

        #expect(play.look() == [.writeFile(file)])

        // And that is all: nothing more happens whatever comes.
        play.send(.connections(.tryAll))
        #expect(play.look().isEmpty)

        #expect(play.state.subscription(of: Self.one.id)?.states == ["blocked"])
    }

    @Test func withoutKeysThatCanBeKeptNothingIsOn() {
        var play = PlayedPush.started(machines: [Self.one])

        play.failsToWriteKeys = true
        _ = play.look()
        play.send(.turn(on: true))

        #expect(play.look() == [.askPermission, .writeKeys(play.shared)])
        #expect(play.file == .missing)
        #expect(play.state.push.keys.hasFailed)
        #expect(play.state.subscription(of: Self.one.id) == nil)

        // Tried again when the app is back.
        play.failsToWriteKeys = false
        play.comeBack()

        #expect(play.file == .found(PushFile(on: true)))
        #expect(play.sent != nil)
    }

    @Test func theStatesThePersonWantsAreKeptAndToldToTheMachines() {
        var play = PlayedPush.on()

        play.send(.tell(of: ["blocked", "error"]))

        #expect(play.file.found?.states == ["blocked", "error"])
        #expect(play.state.subscription(of: Self.one.id)?.states == ["blocked", "error"])
        #expect(play.requests.count == 1)
    }

    // MARK: What the person allows

    @Test func refusedTheWishStaysAndNobodyIsTold() {
        var play = PlayedPush.started(machines: [Self.one])

        play.answer = .denied
        play.send(.turn(on: true))

        #expect(play.state.push.isOn)
        #expect(play.file.found?.on == true)
        #expect(play.requests.isEmpty)

        // Looked at each time the app is in front, and never asked again.
        _ = play.look()
        play.comeBack()
        #expect(play.look() == [.lookAtPermission])

        play.permission = .allowed
        play.comeBack()
        #expect(play.sent != nil)
    }

    @Test func takenBackTheRegistrationStaysAndIsNotRefreshed() {
        var play = PlayedPush.on()

        play.permission = .denied
        play.now += 2 * 86_400_000
        play.comeBack()

        #expect(play.look() == [.lookAtPermission])
        #expect(play.requests.count == 1)
        #expect(play.shared.device != nil)
    }

    @Test func givenAgainApplesTokenIsAskedForAndTheServerTold() {
        var play = PlayedPush.on()

        play.permission = .denied
        play.comeBack()
        play.permission = .allowed
        _ = play.look()
        play.comeBack()

        #expect(play.look().prefix(2) == [.lookAtPermission, .askForToken])
        #expect(play.requests.count == 2)
    }

    /// The app ended while the system's question was up.
    @Test func whoWasNotAskedYetIsAsked() {
        var play = PlayedPush.on()

        play.permission = .notAsked
        play.restart()

        #expect(play.permission == .allowed)
        #expect(play.effects.filter { $0 == .askPermission }.count == 1)

        // Once: a system that says the same again is not asked for ever.
        play.permission = .notAsked
        play.answer = .notAsked
        play.restart()

        #expect(play.effects.filter { $0 == .askPermission }.count == 1)
    }

    // MARK: The token

    @Test func anotherTokenIsToldTheServer() throws {
        var play = PlayedPush.on()

        play.send(.token("cd02"))

        #expect(try #require(play.sent).registration.target == "cd02")
        #expect(play.requests.count == 2)

        play.answer(.stored(refreshAfter: 86_400))
        play.send(.token("cd02"))
        #expect(play.requests.count == 2)
    }

    @Test func everyStartAsksForTheTokenAndTellsNothingThatIsKnown() {
        var play = PlayedPush.on()

        play.restart()

        #expect(play.effects == [.readFile, .readKeys, .lookAtPermission, .askForToken])
        #expect(play.requests.count == 1)
        #expect(play.state.push.registered != nil)
    }

    @Test(arguments: [true, false])
    func withoutATokenItIsAskedForAtTheNextReturnOrNetwork(saysNothing: Bool) {
        var play = PlayedPush.started(machines: [Self.one])

        play.token = nil
        play.saysNothing = saysNothing
        play.send(.turn(on: true))

        #expect(play.requests.isEmpty)
        #expect(play.effects.filter { $0 == .askForToken }.count == 1)

        play.comeBack()
        #expect(play.effects.filter { $0 == .askForToken }.count == 2)

        play.token = "ab01"
        play.saysNothing = false
        play.send(.networkChanged(at: play.moment))
        #expect(play.effects.filter { $0 == .askForToken }.count == 3)
        #expect(play.requests.count == 1)
    }

    // MARK: Time

    @Test func aDayLaterTheServerIsToldAgain() {
        var play = PlayedPush.on()

        play.now += 86_400_000 - 1
        play.comeBack()
        #expect(play.requests.count == 1)

        play.now += 1
        play.comeBack()
        #expect(play.requests.count == 2)

        play.answer(.stored(refreshAfter: 86_400))
        play.restart()
        #expect(play.requests.count == 2)

        // A clock that was set back does not say how long it was.
        play.now -= 1
        play.restart()
        #expect(play.requests.count == 3)
    }

    // MARK: The machines

    @Test func aNewMachineGetsKeysAndIsToldTheServer() throws {
        var play = PlayedPush.on()
        let before = play.shared

        play.send(.machines(.add(Self.two.id, .sample("Attic", host: "attic.example"))))
        #expect(play.shared == before, "a machine that is only tried")

        play.send(.machines(.save(Self.two.id)))

        #expect(play.shared.machines.map(\.name) == ["Workshop", "Attic"])
        #expect(play.shared.machines.first == before.machines.first)
        #expect(play.shared.device == before.device)
        #expect(play.keys == .found(play.shared))
        #expect(try #require(play.sent).registration.subscriptions.count == 2)
        #expect(play.state.subscription(of: Self.two.id) != nil)
    }

    @Test func aRenamedMachineIsRenamedInTheKeysAlone() {
        var play = PlayedPush.on()
        let before = play.shared.machines[0]

        play.send(.machines(.change(Self.one.id, to: .sample("Cellar"))))

        #expect(play.look() == [.writeKeys(play.shared)])
        #expect(play.shared.machines[0].name == "Cellar")
        #expect(play.shared.machines[0].phone == before.phone)
        #expect(play.requests.count == 1)
    }

    @Test(arguments: [
        MachineDraft.sample(host: "other.example"), .sample(port: "2222"), .sample(user: "root"),
    ])
    func aMachineReachedOtherwiseGetsOtherKeys(draft: MachineDraft) throws {
        var play = PlayedPush.on()
        let before = play.shared.machines[0]

        play.send(.machines(.change(Self.one.id, to: draft)))

        let after = play.shared.machines[0]

        #expect(after.phone != before.phone)
        #expect(after.key != before.key)
        #expect(after.secret != before.secret)
        #expect(after.address != before.address)
        #expect(after.name == "Workshop")
        #expect(try #require(play.sent).registration.subscriptions.map(\.id) == [after.phone])

        // Written once, whole, and never without the machine.
        #expect(play.look().filter { if case .writeKeys = $0 { true } else { false } } == [.writeKeys(play.shared)])
    }

    /// The list says the other address, and the run ended before the keys did.
    @Test func anEditWhoseKeysWereNotKeptAnyMoreCountsAtTheNextStart() throws {
        var play = PlayedPush.on(machines: [Self.one, Self.two])
        let before = play.shared
        var edited = Self.one

        edited.host = "other.example"
        play.machines = .found([edited, Self.two])
        play.restart()

        #expect(play.shared.machines[0].phone != before.machines[0].phone)
        #expect(play.shared.machines[0].key != before.machines[0].key)
        #expect(play.shared.machines[1] == before.machines[1])
        #expect(play.keys == .found(play.shared))
        #expect(try #require(play.sent).registration.subscriptions.map(\.id) == play.shared.machines.map(\.phone))
    }

    /// The same place, typed otherwise, is no other computer.
    @Test func anAddressTypedOtherwiseKeepsItsKeys() {
        var play = PlayedPush.on()
        let before = play.shared

        play.send(.machines(.change(Self.one.id, to: .sample(host: "Workshop.Example."))))
        #expect(play.shared == before)

        play.restart()
        #expect(play.shared == before)
        #expect(play.requests.count == 1)
    }

    @Test func aMachineThatWentIsTakenOffTheServer() throws {
        var play = PlayedPush.on(machines: [Self.one, Self.two])

        play.send(.machines(.remove(Self.one.id)))

        #expect(play.shared.machines.map(\.name) == ["Attic"])
        #expect(play.keys == .found(play.shared))
        #expect(try #require(play.sent).registration.subscriptions.map(\.id) == [play.shared.machines[0].phone])
        #expect(play.state.subscription(of: Self.one.id) == nil)
    }

    /// A list that cannot be read has no machine either.
    @Test(arguments: [Kept<[MachineRecord]>.closed, .unreadable(isFromANewerApp: false), .unreadable(isFromANewerApp: true)])
    func aListThatCannotBeReadTakesNoKeysAway(list: Kept<[MachineRecord]>) {
        var play = PlayedPush.on()
        let before = play.shared

        play.machines = list
        play.now += 2 * 86_400_000
        play.restart()

        #expect(play.shared == before)
        #expect(play.requests.count == 1)

        play.machines = .found([Self.one])
        play.send(.machines(.filesRead(machines: play.machines, hosts: .missing)))

        #expect(play.shared == before)
        #expect(play.requests.count == 2)
    }

    @Test func noMoreMachinesThanTheServerTakes() throws {
        let machines = (1...66).map { MachineRecord.sample($0, name: "Machine \($0)", host: "\($0).example") }
        var play = PlayedPush.on(machines: machines)

        #expect(play.shared.machines.map(\.machine) == machines.prefix(64).map(\.id.rawValue))
        #expect(play.state.subscription(of: machines[64].id) == nil)

        // One that goes makes room for the next.
        play.send(.machines(.remove(machines[0].id)))

        #expect(play.shared.machines.map(\.machine) == machines[1...64].map(\.id.rawValue))
        #expect(try #require(play.sent).registration.subscriptions.count == 64)
    }

    @Test func aMachineUnderTwoNamesIsToldOnce() {
        var play = PlayedPush.on(machines: [Self.one, Self.two])
        let list = SavedList(catalog: Catalog(id: "C", revision: 1))

        #expect(play.state.subscription(of: Self.two.id) != nil)

        play.send(.savedListsRead([Self.one.id: list, Self.two.id: list]))

        #expect(play.state.sameAs == [Self.two.id: Self.one.id])
        #expect(play.state.subscription(of: Self.one.id) != nil)
        #expect(play.state.subscription(of: Self.two.id) == nil)

        // Once the first name went, the second one is told.
        play.send(.machines(.remove(Self.one.id)))
        #expect(play.state.subscription(of: Self.two.id) != nil)
    }

    // MARK: Turned off

    @Test func turnedOffItIsSilentAtOnceAndTheServerIsToldThen() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))

        #expect(play.look() == [
            .giveUpToken,
            .takeNoticesAway,
            .writeFile(PushFile()),
            .writeKeys(PushShared(leaving: [device])),
            .end(device),
        ])
        #expect(play.state.subscription(of: Self.one.id) == nil)

        play.answer(.ended)

        #expect(play.keys == .found(PushShared()))
        #expect(play.look() == [.writeKeys(PushShared())])
    }

    /// The registration is kept until the server said that it is gone.
    @Test func turnedOffWithoutANetworkItIsEndedAtTheNextChance() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))
        play.answer(.noAnswer)

        #expect(play.keys == .found(PushShared(leaving: [device])))
        #expect(play.requests.count == 2)

        play.restart()
        #expect(play.requests(since: 2) == [.end(device)])
        #expect(!play.effects.contains(.askForToken))

        play.answer(.ended)
        #expect(play.keys == .found(PushShared()))
    }

    @Test func turnedOnAgainItIsAnotherRegistrationAndTheOldOneStillGoes() throws {
        var play = PlayedPush.on()
        let old = play.shared

        play.send(.turn(on: false))
        play.answer(.noAnswer)
        play.send(.turn(on: true))
        play.endWait()

        let sent = try #require(play.sent)

        #expect(sent.device != old.device)
        #expect(sent.registration.subscriptions.map(\.address) != old.machines.map(\.address))
        #expect(play.shared.leaving == [try #require(old.device)])

        play.answer(.stored(refreshAfter: 86_400))
        #expect(play.requests.last == .end(try #require(old.device)))

        play.answer(.ended)
        #expect(play.shared.leaving.isEmpty)
        #expect(play.shared.device == sent.device)
    }

    // MARK: What was kept and what was not

    /// The app was deleted, and with it its file. The keychain may still have its item.
    @Test func installedAgainTheOldRegistrationIsEnded() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.file = .missing
        play.restart()

        #expect(!play.state.push.isOn)
        #expect(play.requests(since: 1) == [.end(device)])
        #expect(play.shared == PushShared(leaving: [device]))
        #expect(!play.effects.contains(.lookAtPermission))
    }

    /// Neither the file nor the item comes to another phone.
    @Test func onANewPhoneNothingIsOn() {
        var play = PlayedPush.started(machines: [Self.one])

        #expect(play.look() == [.readFile, .readKeys])
        #expect(!play.state.push.isOn)
    }

    @Test(arguments: [Kept<PushShared>.missing, .unreadable(isFromANewerApp: false)])
    func withoutItsKeysItBeginsAnew(keys: Kept<PushShared>) throws {
        var play = PlayedPush.on()
        let old = play.shared

        play.keys = keys
        play.restart()

        let sent = try #require(play.sent)

        #expect(play.requests.count == 2)
        #expect(sent.device != old.device)
        #expect(play.keys == .found(play.shared))
        #expect(play.shared.machines[0].phone != old.machines[0].phone)
    }

    @Test func aBrokenFileSaysThatNobodyIsToBeTold() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.file = .unreadable(isFromANewerApp: false)
        play.restart()

        #expect(play.file == .found(PushFile()))
        #expect(play.requests.last == .end(device))
    }

    /// What a newer app wrote is left alone, and so is the server.
    @Test func aNewerAppsFileIsLeftAlone() {
        var play = PlayedPush.on()

        play.file = .unreadable(isFromANewerApp: true)
        play.restart()
        play.send(.turn(on: false))
        play.send(.turn(on: true))
        play.comeBack()

        #expect(play.requests.count == 1)
        #expect(play.effects.filter { $0 != .readFile && $0 != .readKeys }.isEmpty)
    }

    /// Its keys, too. But who does not want to be told any more is heard.
    @Test func withANewerAppsKeysOnlyOffIsWritten() {
        var play = PlayedPush.on()

        play.keys = .unreadable(isFromANewerApp: true)
        play.restart()
        #expect(play.look() == [.readFile, .readKeys])

        play.send(.turn(on: false))
        #expect(play.look() == [.giveUpToken, .takeNoticesAway, .writeFile(PushFile())])

        play.send(.turn(on: true))
        play.comeBack()
        #expect(play.look().isEmpty)
        #expect(play.keys == .unreadable(isFromANewerApp: true))
        #expect(play.requests.count == 1)
    }

    /// While the phone is locked neither may be handed out, which says nothing of what is
    /// in it.
    @Test(arguments: [true, false])
    func whatIsNotHandedOutIsAskedForAgain(isTheFile: Bool) {
        var play = PlayedPush.on()
        let file = play.file
        let keys = play.keys

        if isTheFile {
            play.file = .closed
        } else {
            play.keys = .closed
        }

        play.restart()
        #expect(play.effects.allSatisfy { [.readFile, .readKeys].contains($0) })

        play.file = file
        play.keys = keys
        play.comeBack()

        #expect(play.state.push.isOn)
        #expect(.found(play.shared) == keys)
        #expect(play.requests.count == 1)
    }

    // MARK: The app is not in front

    @Test func whileTheAppIsAwayNobodyIsAsked() {
        var play = PlayedPush.on()

        play.leave()
        play.send(.token("cd02"))
        play.send(.tell(of: ["done"]))

        #expect(play.requests.count == 1)
        #expect(play.file.found?.states == ["done"])

        play.comeBack()
        #expect(play.requests.count == 2)
    }
}
