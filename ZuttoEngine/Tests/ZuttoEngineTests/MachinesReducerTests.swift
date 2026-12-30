//
//  MachinesReducerTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoEngine

/// The machines' reducer: whole states and effects, and what it hands back.
struct MachinesReducerTests {
    private typealias Reduced = (effects: [MachinesEffect], changes: MachineChanges)

    private let one = Bench.machineID(1)
    private let two = Bench.machineID(2)

    private func reduce(_ machines: inout MachinesState, _ action: MachinesAction) -> Reduced {
        machinesReduce(machines: &machines, action: action)
    }

    /// Two machines at one place and one elsewhere, with the host keys of both places.
    private var listed: MachinesState {
        var machines = MachinesState()

        machines.records = [.sample(1, name: "Workshop"), .sample(2, name: "Workshop as root", user: "root"), .sample(3, name: "Attic", host: "attic.example")]
        machines.hosts = [Self.workshopKey, Self.atticKey]
        machines.phoneKey = .ready(line: "a line")

        return machines
    }

    private static let workshopKey = KnownHost(host: "workshop.example", port: 22, key: "ssh-ed25519 AAAA workshop")
    private static let atticKey = KnownHost(host: "attic.example", port: 22, key: "ssh-ed25519 AAAA attic")

    // MARK: Adding

    @Test func aNewMachineIsLoggedInToAndNotSaved() {
        var machines = MachinesState()
        let reduced = reduce(&machines, .add(one, .sample("  Workshop ")))
        var expected = MachinesState()

        expected.records = [.sample(1)]
        expected.tried = one

        #expect(machines == expected)
        #expect(machines.saved.isEmpty)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges(toConnect: [one]))
    }

    @Test func aTriedMachineIsSavedWithItsHostKey() {
        var machines = MachinesState()

        _ = reduce(&machines, .add(one, .sample("Workshop")))

        // Its key is trusted before it is saved, and written with it.
        #expect(machines.keep(Self.workshopKey).isEmpty)

        let reduced = reduce(&machines, .save(one))

        #expect(machines.tried == nil)
        #expect(machines.saved == [.sample(1)])
        #expect(Set(reduced.effects.map { "\($0)" }) == Set([
            MachinesEffect.write(.machines([.sample(1)])), .write(.knownHosts([Self.workshopKey])),
        ].map { "\($0)" }))
        #expect(reduced.changes == MachineChanges())
    }

    @Test func removingATriedMachineLeavesNothingAndWritesNothing() {
        var machines = MachinesState()

        _ = reduce(&machines, .add(one, .sample("Workshop")))
        _ = machines.keep(Self.workshopKey)

        let reduced = reduce(&machines, .remove(one))

        #expect(machines == MachinesState())
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges(gone: [one]))
    }

    @Test func anotherTriedMachineTakesThePlaceOfTheOneBefore() {
        var machines = MachinesState()

        _ = reduce(&machines, .add(one, .sample("Workshop")))

        let reduced = reduce(&machines, .add(two, .sample("Attic", host: "attic.example")))

        #expect(machines.records.map(\.id) == [two])
        #expect(machines.tried == two)
        #expect(reduced.changes == MachineChanges(toConnect: [two], gone: [one]))
    }

    @Test func changingATriedMachineWritesNothing() {
        var machines = MachinesState()

        _ = reduce(&machines, .add(one, .sample("Workshop")))

        let reduced = reduce(&machines, .change(one, to: .sample("Workshop", host: "attic.example")))

        #expect(machines.tried == one)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges(toConnect: [one]))
    }

    @Test func aDraftWithAProblemAddsNothing() {
        var machines = listed

        for draft in [
            MachineDraft(), .sample("workshop", host: "cellar.example"), .sample("Cellar", host: "a b"),
            .sample("Cellar", port: "0"), .sample("Cellar", user: ""), .sample("Cellar"), .sample("Cellar", user: "root"),
        ] {
            let reduced = reduce(&machines, .add(Bench.machineID(9), draft))

            #expect(reduced.effects.isEmpty)
            #expect(reduced.changes == MachineChanges())
        }

        #expect(machines == listed)
    }

    @Test func anIdIsAddedOnce() {
        var machines = MachinesState()

        _ = reduce(&machines, .add(one, .sample("Workshop")))

        let state = machines
        let reduced = reduce(&machines, .add(one, .sample("Attic", host: "attic.example")))

        #expect(machines == state)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges())
    }

    // MARK: Changing

    @Test func aNewNameIsWrittenAndLogsInNowhere() {
        var machines = listed
        let reduced = reduce(&machines, .change(one, to: .sample("Bench")))
        var expected = listed

        expected.records[0].name = "Bench"

        #expect(machines == expected)
        #expect(reduced.effects == [.write(.machines(expected.records))])
        #expect(reduced.changes == MachineChanges())
    }

    @Test func aMachineReachedAsAnotherUserIsLoggedInToAndKeepsItsHostKey() {
        var machines = listed
        let reduced = reduce(&machines, .change(one, to: .sample("Workshop", user: "zoë")))
        var expected = listed

        expected.records[0].user = "zoë"

        #expect(machines == expected)
        #expect(reduced.effects == [.write(.machines(expected.records))])
        #expect(reduced.changes == MachineChanges(toConnect: [one]))
    }

    @Test func aMachineReachedElsewhereLeavesItsPlacesHostKeyToTheOthersThere() {
        var machines = listed
        let reduced = reduce(&machines, .change(one, to: .sample("Workshop", host: "cellar.example", port: "2222")))
        var expected = listed

        expected.records[0].host = "cellar.example"
        expected.records[0].port = 2222

        #expect(machines == expected)
        #expect(reduced.effects == [.write(.machines(expected.records))])
        #expect(reduced.changes == MachineChanges(toConnect: [one]))
    }

    @Test func theLastMachineThatLeavesAPlaceTakesItsHostKeyAlong() {
        var machines = listed
        let reduced = reduce(&machines, .change(Bench.machineID(3), to: .sample("Attic", host: "loft.example")))
        var expected = listed

        expected.records[2].host = "loft.example"
        expected.hosts = [Self.workshopKey]

        #expect(machines == expected)
        #expect(reduced.effects == [.write(.machines(expected.records)), .write(.knownHosts([Self.workshopKey]))])
        #expect(reduced.changes == MachineChanges(toConnect: [Bench.machineID(3)]))
    }

    @Test func aHostsCapitalsAreNoOtherPlace() {
        var machines = listed
        let reduced = reduce(&machines, .change(Bench.machineID(3), to: .sample("Attic", host: "Attic.Example")))

        #expect(machines.hosts == listed.hosts)
        #expect(machines.records[2].host == "Attic.Example")
        #expect(reduced.changes == MachineChanges())
    }

    @Test func aChangeThatChangesNothingOrWillNotDoIsNotMade() {
        var machines = listed

        for (id, draft) in [
            (one, MachineDraft.sample("Workshop")),
            (one, .sample("attic")),
            (one, .sample("Workshop", port: "x")),
            (one, .sample("Workshop", user: "root")),
            (Bench.machineID(9), .sample("Cellar", host: "cellar.example")),
        ] {
            let reduced = reduce(&machines, .change(id, to: draft))

            #expect(reduced.effects.isEmpty)
            #expect(reduced.changes == MachineChanges())
        }

        #expect(machines == listed)
    }

    // MARK: Removing

    @Test func aRemovedMachineLeavesItsHostKeyWhileAnotherIsListedThere() {
        var machines = listed
        let reduced = reduce(&machines, .remove(one))
        var expected = listed

        expected.records.remove(at: 0)

        #expect(machines == expected)
        #expect(reduced.effects == [.write(.machines(expected.records))])
        #expect(reduced.changes == MachineChanges(gone: [one]))

        let last = reduce(&machines, .remove(two))

        expected.records.remove(at: 0)
        expected.hosts = [Self.atticKey]

        #expect(machines == expected)
        #expect(last.effects == [.write(.machines(expected.records)), .write(.knownHosts([Self.atticKey]))])
        #expect(last.changes == MachineChanges(gone: [two]))
    }

    @Test func aMachineThatIsNotListedIsNotRemoved() {
        var machines = listed
        let reduced = reduce(&machines, .remove(Bench.machineID(9)))

        #expect(machines == listed)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges())
    }

    // MARK: Trusting

    @Test func aTrustedHostKeyIsKeptForAPlaceThatHasNoneAndNeverInPlaceOfOne() {
        var machines = listed
        let another = KnownHost(host: "ATTIC.example.", port: 22, key: "ssh-ed25519 AAAA another key")
        let cellar = KnownHost(host: "cellar.example", port: 22, key: "ssh-ed25519 AAAA cellar")

        machines.records.append(.sample(4, name: "Cellar", host: "cellar.example"))

        let before = machines

        // The same key again, and another key for a place that has one: neither is kept.
        #expect(machines.keep(Self.atticKey).isEmpty)
        #expect(machines.keep(another).isEmpty)
        #expect(machines == before)

        #expect(machines.keep(cellar) == [.write(.knownHosts([Self.workshopKey, Self.atticKey, cellar]))])
        #expect(machines.hostKey(at: HostPlace(host: "attic.EXAMPLE", port: 22)) == Self.atticKey.key)
        #expect(machines.hostKey(at: HostPlace(host: "attic.example", port: 2222)) == nil)
    }

    // MARK: Writing

    @Test func aWriteThatFailedIsMadeAgainWithTheNextChange() {
        var machines = listed

        _ = reduce(&machines, .wrote(.knownHosts, succeeded: false))

        #expect(machines.unsaved == [.knownHosts])
        #expect(machines.storage == .notSaved)

        let reduced = reduce(&machines, .change(one, to: .sample("Bench")))

        #expect(reduced.effects == [.write(.machines(machines.records)), .write(.knownHosts(machines.hosts))])
        #expect(machines.storage == .notSaved)

        _ = reduce(&machines, .wrote(.machines, succeeded: true))

        #expect(machines.storage == .notSaved)

        _ = reduce(&machines, .wrote(.knownHosts, succeeded: true))

        #expect(machines.unsaved.isEmpty)
        #expect(machines.storage == .ready)
    }

    // MARK: Reading

    @Test func whatTheFilesSayIsListedAndLoggedInTo() {
        var machines = MachinesState()
        let reduced = reduce(&machines, .filesRead(machines: .found(listed.records), hosts: .found(listed.hosts)))
        var expected = MachinesState()

        expected.records = listed.records
        expected.hosts = listed.hosts
        expected.isRead = true

        #expect(machines == expected)
        #expect(machines.storage == .ready)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges(toConnect: listed.records.map(\.id)))
    }

    @Test func filesThatAreNotThereAreAnEmptyListThatIsReady() {
        var machines = MachinesState()
        let reduced = reduce(&machines, .filesRead(machines: .missing, hosts: .missing))
        var expected = MachinesState()

        expected.isRead = true

        #expect(machines == expected)
        #expect(machines.storage == .ready)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges())
    }

    @Test(arguments: [
        (Kept<[MachineRecord]>.unreadable(isFromANewerApp: true), Kept<[KnownHost]>.found([]), Storage.unreadable(isFromANewerApp: true), [KeptFile.machines: Unreadable.newer]),
        (.unreadable(isFromANewerApp: false), .missing, .unreadable(isFromANewerApp: false), [.machines: .broken]),
        (.found([.sample(1)]), .unreadable(isFromANewerApp: false), .unreadable(isFromANewerApp: false), [.knownHosts: .broken]),
        (.unreadable(isFromANewerApp: false), .unreadable(isFromANewerApp: true), .unreadable(isFromANewerApp: true), [.machines: .broken, .knownHosts: .newer]),
        (.closed, .found([]), .notReadableNow, [.machines: .closed]),
        (.closed, .closed, .notReadableNow, [.machines: .closed, .knownHosts: .closed]),
        (.closed, .unreadable(isFromANewerApp: false), .unreadable(isFromANewerApp: false), [.machines: .closed, .knownHosts: .broken]),
    ])
    func whileAFileCannotBeReadNothingIsShownAddedOrWritten(
        records: Kept<[MachineRecord]>, hosts: Kept<[KnownHost]>, storage: Storage, unreadable: [KeptFile: Unreadable]
    ) {
        var machines = MachinesState()
        let reduced = reduce(&machines, .filesRead(machines: records, hosts: hosts))
        var expected = MachinesState()

        expected.unreadable = unreadable

        #expect(machines == expected)
        #expect(machines.storage == storage)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges())

        for action in [MachinesAction.add(one, .sample()), .change(one, to: .sample("Bench")), .remove(one)] {
            let reduced = reduce(&machines, action)

            #expect(reduced.effects.isEmpty)
            #expect(reduced.changes == MachineChanges())
        }

        #expect(machines.keep(Self.atticKey).isEmpty)
        #expect(machines == expected)
    }

    @Test func aListThatBecomesUnreadableTakesItsMachinesAlong() {
        var machines = listed
        let reduced = reduce(&machines, .filesRead(machines: .unreadable(isFromANewerApp: true), hosts: .found(listed.hosts)))

        #expect(machines.records.isEmpty)
        #expect(machines.hosts.isEmpty)
        #expect(reduced.changes == MachineChanges(gone: listed.records.map(\.id)))
    }

    @Test func startingOverSetsAsideWhatCannotBeReadAndNothingElse() {
        var machines = listed

        #expect(reduce(&machines, .startOver).effects.isEmpty)
        #expect(machines == listed)

        machines = MachinesState()
        _ = reduce(&machines, .filesRead(machines: .unreadable(isFromANewerApp: false), hosts: .unreadable(isFromANewerApp: true)))

        #expect(reduce(&machines, .startOver).effects == [.setAside([.machines, .knownHosts])])

        _ = reduce(&machines, .filesRead(machines: .found([.sample(1)]), hosts: .unreadable(isFromANewerApp: true)))

        #expect(reduce(&machines, .startOver).effects == [.setAside([.knownHosts])])

        // A file the phone only did not hand out is read again, and never set aside: it may be whole.
        _ = reduce(&machines, .filesRead(machines: .closed, hosts: .closed))

        #expect(machines.storage == .notReadableNow)
        #expect(reduce(&machines, .startOver).effects == [.readFiles])

        _ = reduce(&machines, .filesRead(machines: .closed, hosts: .unreadable(isFromANewerApp: true)))

        #expect(machines.storage == .unreadable(isFromANewerApp: true))
        #expect(reduce(&machines, .startOver).effects == [.setAside([.knownHosts])])

        // What was set aside is missing at the reading that follows, and the rest is shown.
        let reduced = reduce(&machines, .filesRead(machines: .found([.sample(1)]), hosts: .missing))

        #expect(machines.storage == .ready)
        #expect(machines.records == [.sample(1)])
        #expect(reduced.changes == MachineChanges(toConnect: [one]))
    }

    // MARK: The key

    @Test func aKeyThatIsThereIsReady() {
        var machines = MachinesState()

        #expect(machines.reading() == [.readFiles, .readKey, .readInstallation])
        #expect(machines.isReadingKey)

        let reduced = reduce(&machines, .keyRead(.found("a line")))

        #expect(machines.phoneKey == .ready(line: "a line"))
        #expect(!machines.isReadingKey)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges(key: .settled))
    }

    @Test func anAnswerAboutTheKeyThatNobodyWaitsForChangesNothing() {
        for key in [PhoneKeyState.making, .ready(line: "a line"), .unusable] {
            for answer in [Kept<String>.found("another"), .missing, .closed, .unreadable(isFromANewerApp: false)] {
                var machines = MachinesState()

                machines.phoneKey = key

                let reduced = reduce(&machines, .keyRead(answer))

                #expect(machines.phoneKey == key)
                #expect(reduced.effects.isEmpty)
                #expect(reduced.changes == MachineChanges())
            }
        }
    }

    @Test func onlyAKeychainWithoutAKeyHasOneMade() {
        var missing = MachinesState()
        var closed = MachinesState()
        var unusable = MachinesState()

        #expect(reduce(&missing, .keyRead(.missing)).effects == [.makeKey])
        #expect(missing.phoneKey == .making)

        let waiting = reduce(&closed, .keyRead(.closed))

        #expect(waiting.effects.isEmpty)
        #expect(waiting.changes == MachineChanges())
        #expect(closed.phoneKey == .awaited)

        let refused = reduce(&unusable, .keyRead(.unreadable(isFromANewerApp: false)))

        #expect(refused.effects.isEmpty)
        #expect(refused.changes == MachineChanges(key: .settled))
        #expect(unusable.phoneKey == .unusable)
    }

    @Test func aKeyThatWasMadeIsReadyAndOneThatNeverCanBeIsUnusable() {
        var made = MachinesState()
        var never = MachinesState()
        var late = MachinesState()

        made.phoneKey = .making
        never.phoneKey = .making
        late.phoneKey = .ready(line: "a line")

        #expect(reduce(&made, .keyMade(.found("a line"))).changes == MachineChanges(key: .settled))
        #expect(made.phoneKey == .ready(line: "a line"))

        #expect(reduce(&never, .keyMade(.unreadable(isFromANewerApp: false))).changes == MachineChanges(key: .settled))
        #expect(never.phoneKey == .unusable)

        #expect(reduce(&late, .keyMade(.found("another"))).changes == MachineChanges())
        #expect(late.phoneKey == .ready(line: "a line"))
    }

    @Test func aKeyThatCouldNotBeMadeNowIsAskedForAgainWhenTheAppIsInFront() {
        var machines = MachinesState()

        machines.phoneKey = .making
        machines.installation = "an id"

        let reduced = reduce(&machines, .keyMade(.closed))

        // It is neither there nor of no use: the machines go on waiting for it.
        #expect(machines.phoneKey == .awaited)
        #expect(reduced.effects.isEmpty)
        #expect(reduced.changes == MachineChanges())
        #expect(machines.readingAgain() == [.readKey])
    }

    @Test func anotherKeyIsMadeOnlyWhereOneIsKnownToBeThereOrOfNoUse() {
        for key in [PhoneKeyState.ready(line: "a line"), .unusable] {
            var machines = MachinesState()

            machines.phoneKey = key

            let reduced = reduce(&machines, .makeNewKey)

            #expect(machines.phoneKey == .making)
            #expect(reduced.effects == [.makeKey])
            #expect(reduced.changes == MachineChanges(key: .renewed))
        }

        var making = MachinesState()

        making.phoneKey = .making

        #expect(reduce(&making, .makeNewKey).effects.isEmpty)
        #expect(making.phoneKey == .making)
    }

    @Test func whileTheKeyIsAwaitedAskingForAnotherAsksTheKeychainAgainAndMakesNone() {
        var machines = MachinesState()

        machines.installation = "an id"

        let reduced = reduce(&machines, .makeNewKey)

        #expect(machines.phoneKey == .awaited)
        #expect(reduced.effects == [.readKey])
        #expect(reduced.changes == MachineChanges())

        // And not twice while the keychain is being asked.
        #expect(reduce(&machines, .makeNewKey).effects.isEmpty)
    }

    // MARK: The installation's id

    @Test func theInstallationsIdIsMadeOnlyWhenTheKeychainHasNone() {
        var machines = MachinesState()

        #expect(reduce(&machines, .installationRead(.missing)).effects == [.makeInstallation])

        let made = reduce(&machines, .installationMade("an id"))

        #expect(made.effects.isEmpty)
        #expect(made.changes.zutto == "an id")
        #expect(machines.installation == "an id")

        // An id that is known stays, whatever is read afterwards, and is said once.
        #expect(reduce(&machines, .installationRead(.found("another id"))) == ([], MachineChanges()))
        #expect(reduce(&machines, .installationRead(.missing)) == ([], MachineChanges()))
        #expect(machines.installation == "an id")

        var kept = MachinesState()
        let found = reduce(&kept, .installationRead(.found("the id")))

        #expect(found.effects.isEmpty)
        #expect(found.changes.zutto == "the id")
        #expect(kept.installation == "the id")
    }

    /// An id the keychain does not hand out, cannot read or cannot keep is left as
    /// it is there, and this run goes by an id of its own, which stays its id
    /// whatever the keychain says later.
    @Test(arguments: [Kept<String>.closed, .unreadable(isFromANewerApp: true), .unreadable(isFromANewerApp: false), .missing])
    func whereTheKeychainHasNoIdForItTheRunGoesByOneOfItsOwn(read: Kept<String>) {
        var machines = MachinesState()
        var effects = reduce(&machines, .installationRead(read)).effects

        // An id that could not be kept is none.
        if read == .missing {
            #expect(effects == [.makeInstallation])

            effects = reduce(&machines, .installationMade(nil)).effects
        }

        #expect(effects == [.nameThisRun])
        #expect(machines.installation == nil)

        let named = reduce(&machines, .runNamed("this run"))

        #expect(named.effects.isEmpty)
        #expect(named.changes.zutto == "this run")
        #expect(machines.run == "this run")

        // The keychain is asked again when the app is in front, and what it says then is kept for the
        // next launch: this run keeps its id.
        #expect(machines.askingTheKeychainAgain().contains(.readInstallation))
        #expect(reduce(&machines, .installationRead(.closed)) == ([], MachineChanges()))
        #expect(machines.askingTheKeychainAgain().contains(.readInstallation))
        #expect(reduce(&machines, .installationRead(.found("the id"))) == ([], MachineChanges()))
        #expect(machines.installation == "the id")
        #expect(machines.run == "this run")
        #expect(reduce(&machines, .runNamed("another run")) == ([], MachineChanges()))
        #expect(machines.run == "this run")
    }

    /// Made and kept at a later asking, the id is the next launch's too.
    @Test func anIdThatIsKeptLaterIsNotThisRuns() {
        var machines = MachinesState()

        _ = reduce(&machines, .installationRead(.closed))
        _ = reduce(&machines, .runNamed("this run"))

        #expect(reduce(&machines, .installationRead(.missing)).effects == [.makeInstallation])
        #expect(reduce(&machines, .installationMade("an id")) == ([], MachineChanges()))
        #expect(machines.installation == "an id")
        #expect(machines.run == "this run")
    }

    // MARK: Reading again

    @Test func whatThePhoneDidNotHandOutIsReadAgainAndNothingElse() {
        var machines = MachinesState()

        #expect(machines.readingAgain() == [.readKey, .readInstallation])

        // What is being asked for is not asked for twice.
        #expect(machines.readingAgain().isEmpty)

        _ = reduce(&machines, .keyRead(.closed))
        _ = reduce(&machines, .installationRead(.closed))

        #expect(machines.readingAgain() == [.readKey, .readInstallation])

        _ = reduce(&machines, .keyRead(.found("a line")))
        _ = reduce(&machines, .installationRead(.found("an id")))

        #expect(machines.readingAgain().isEmpty)

        machines.unreadable = [.machines: .newer, .knownHosts: .broken]
        machines.phoneKey = .unusable

        #expect(machines.readingAgain().isEmpty)

        machines.unreadable = [.machines: .closed]

        #expect(machines.readingAgain() == [.readFiles])
    }

    @Test func aWriteThatFailedIsMadeAgainWhenTheAppIsInFront() {
        var machines = listed

        machines.installation = "an id"
        _ = reduce(&machines, .wrote(.knownHosts, succeeded: false))

        #expect(machines.readingAgain() == [.write(.knownHosts(machines.hosts))])

        _ = reduce(&machines, .wrote(.knownHosts, succeeded: true))

        #expect(machines.readingAgain().isEmpty)
    }
}
