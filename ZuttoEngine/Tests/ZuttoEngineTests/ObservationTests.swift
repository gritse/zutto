//
//  ObservationTests.swift
//  ZuttoEngineTests
//

import Observation
import Testing
@testable import ZuttoEngine
import ZuttoSSH

/// Who is told when something changes: a property tells whoever read it, when its
/// value changed, and nobody otherwise. Everything is done as a screen does it, and
/// the machines answer through the played network.
@MainActor
struct ObservationTests {
    private let bench = Bench()
    private let store: ZuttoStore
    private let one: Machine
    private let two: Machine

    /// Two machines, each with a login that is held.
    init() async throws {
        store = await bench.store()
        one = try Self.added(.sample("One", host: "one.example"), to: store)
        two = try Self.added(.sample("Two", host: "two.example"), to: store)

        #expect(await eventually { bench.ssh.held == 2 })
    }

    private static func added(_ draft: MachineDraft, to store: ZuttoStore) throws -> Machine {
        let id = try #require(store.addAndSave(draft))

        return try #require(store.machine(id))
    }

    /// Whether whoever reads `read` is told of what `change` does.
    private func isTold(of change: () async -> Void, reading read: () -> Void) async -> Bool {
        let told = Told()

        withObservationTracking(read) {
            told.value = true
        }

        await change()

        return told.value
    }

    /// Observation tells from whichever thread the change is made on; here that is the main actor.
    private nonisolated final class Told: @unchecked Sendable {
        var value = false
    }

    /// Has the first machine's login end, which is held longest, and waits until the
    /// store took the answer. The second machine's stays held.
    private func endLogin(_ answer: FakeSSHConnector.Answer) async {
        bench.ssh.answer(answer)

        #expect(await eventually { !isUnderWay })
    }

    /// Whether a login to the first machine is under way.
    private var isUnderWay: Bool {
        store.state.connections.records[one.id]?.phase == .trying
    }

    /// Everything a screen can read that a change to the first machine's standing must leave alone.
    private var others: [(String, () -> Void)] {
        [
            ("the machine's name", { _ = one.name }),
            ("the machine's host, port, user and system", { _ = (one.host, one.port, one.user, one.system) }),
            ("the machine's host key", { _ = one.hostKey }),
            ("the other machine's standing", { _ = two.standing }),
            ("the other machine's question", { _ = two.hostKeyQuestion }),
            ("the other machine's host key", { _ = (two.hostKey, two.changedHostKey) }),
            ("the list of machines", { _ = store.machines }),
            ("the lookup of a machine", { _ = store.machine(two.id) }),
            ("whether the list is kept", { _ = store.storage }),
            ("the phone's key", { _ = store.phoneKey }),
            ("what will not do in a form", { _ = store.problems(in: .sample("Three", host: "three.example")) }),
        ]
    }

    @Test func aLoginThatEndsTellsItsMachinesReadersAndNobodyElse() async throws {
        #expect(await isTold(of: { await endLogin(.trouble(.loginRefused)) }, reading: { _ = one.standing }))
        #expect(one.standing == .troubled(Trouble(.loginRefused)))

        // Each reader below is asked with a change of its own: a login that is taken and the agent that
        // answers behind it, or the connection ended by the machine, which is tried again by itself.
        for (what, read) in others {
            guard one.standing == .connected else {
                // The second machine's login is held longest: it is put behind the first one's.
                store.tryAgain(one.id)
                #expect(await eventually { bench.ssh.held == 2 })

                let standing = one.standing

                #expect(await !isTold(of: { await endFirstMachinesLogin(.loggedIn) }, reading: read), "\(what)")
                #expect(one.standing != standing, "\(what)")

                continue
            }

            let link = try #require(bench.ssh.links.last)

            #expect(await !isTold(of: { await end(link) }, reading: read), "\(what)")
            #expect(one.standing == Self.lost, "\(what)")
        }
    }

    /// A machine whose connection was lost, which whoever follows its agent tries again.
    private static let lost = Standing.troubled(Trouble(.connectionLost, isTriedAgain: true))

    /// Has the machine end a connection, and waits until the store took that and
    /// whoever follows the machine's agent said so too.
    private func end(_ link: FakeSSHLink) async {
        link.tell(.ended(.machineClosed))

        #expect(await eventually { one.standing == Self.lost })
    }

    /// Ends the login of the first machine, which is the newest that is held, and
    /// waits until the store took the answer: a login that is taken, until the
    /// machine's agent answered behind it.
    private func endFirstMachinesLogin(_ answer: FakeSSHConnector.Answer) async {
        bench.ssh.answerNewest(answer)

        #expect(await eventually { !isUnderWay })

        if case .loggedIn = answer {
            #expect(await eventually { one.standing == .connected })
        }
    }

    @Test func aHostKeyThatIsShownAndTrustedTellsItsMachinesReadersAndNoOtherMachines() async throws {
        let key = SSHHostKey.fresh()

        #expect(await isTold(of: { await endLogin(.trouble(.unknownHostKey(key))) }, reading: { _ = one.hostKeyQuestion }))

        let question = try #require(one.hostKeyQuestion)

        // Trusted, it is the machine's host key: its readers are told, and the other machine's are not.
        #expect(await isTold(of: { store.trust(question) }, reading: { _ = one.hostKey }))
        #expect(one.hostKey == question.shown)

        store.remove(one.id)

        let again = try Self.added(.sample("One", host: "one.example"), to: store)

        #expect(await eventually { bench.ssh.held == 2 })

        bench.ssh.answerNewest(.trouble(.unknownHostKey(key)))

        #expect(await eventually { again.hostKeyQuestion != nil })

        let asked = try #require(again.hostKeyQuestion)

        #expect(await !isTold(of: { store.trust(asked) }, reading: { _ = (two.hostKey, two.hostKeyQuestion, two.standing) }))
        #expect(again.hostKey == asked.shown)
    }

    @Test func aNewNameTellsItsReadersAndNotTheList() async {
        let change = { _ = store.change(one.id, to: .sample("Uno", host: "one.example")) }

        #expect(await isTold(of: change, reading: { _ = one.name }))
        #expect(one.name == "Uno")

        for (what, read) in [
            ("the machine's standing", { _ = one.standing }),
            ("the machine's host", { _ = one.host }),
            ("the other machine's name", { _ = two.name }),
            ("the list of machines", { _ = store.machines }),
            ("the lookup of the machine", { _ = store.machine(one.id) }),
        ] as [(String, () -> Void)] {
            let name = one.name == "Uno" ? "One" : "Uno"

            #expect(await !isTold(of: { _ = store.change(one.id, to: .sample(name, host: "one.example")) }, reading: read), "\(what)")
            #expect(one.name == name)
        }
    }

    @Test func whatAFormAsksIsAskedAgainWhenTheListChangesUnderIt() async {
        let draft = MachineDraft.sample("Uno", host: "three.example")
        let problems = { _ = store.problems(in: draft) }

        #expect(store.problems(in: draft).isEmpty)

        // Another machine takes the name, and then the place: the form's body is drawn again each time.
        #expect(await isTold(of: { _ = store.change(one.id, to: .sample("Uno", host: "one.example")) }, reading: problems))
        #expect(store.problems(in: draft) == [.name: .nameTaken])

        #expect(await isTold(of: { _ = store.change(two.id, to: .sample("Two", host: "three.example")) }, reading: problems))
        #expect(store.problems(in: draft) == [.name: .nameTaken, .host: .alreadyListed])

        #expect(await isTold(of: { store.remove(one.id) }, reading: problems))
        #expect(store.problems(in: draft) == [.host: .alreadyListed])
    }

    @Test func aMachineThatComesOrGoesTellsTheListsReadersAndNoMachines() async throws {
        #expect(await isTold(of: { _ = store.addAndSave(.sample("Three", host: "three.example")) }, reading: { _ = store.machines }))

        let three = try #require(store.machines.last)

        #expect(await !isTold(of: { _ = store.addAndSave(.sample("Four", host: "four.example")) }, reading: { _ = (one.standing, one.name, two.standing) }))
        #expect(await isTold(of: { store.remove(three.id) }, reading: { _ = store.machine(two.id) }))
        #expect(await !isTold(of: { store.remove(two.id) }, reading: { _ = (one.standing, one.name, one.hostKey) }))
    }

    @Test func whatChangesNothingTellsNobody() async {
        let everything = {
            _ = (store.machines, store.storage, store.phoneKey)
            _ = (one.name, one.standing, one.hostKey, one.hostKeyQuestion, one.changedHostKey)
        }

        // A login is under way already, so trying again asks nothing.
        #expect(await !isTold(of: { store.tryAgain(one.id) }, reading: everything))
        #expect(await !isTold(of: { _ = store.addAndSave(.sample("one", host: "three.example")) }, reading: everything))
        #expect(await !isTold(of: { _ = store.addAndSave(.sample("Three", host: "ONE.example")) }, reading: everything))
        #expect(await !isTold(of: { _ = store.change(one.id, to: .sample("One", host: "one.example")) }, reading: everything))
        #expect(await !isTold(of: { store.remove(Bench.machineID(99)) }, reading: everything))
        #expect(await !isTold(of: { store.startOver() }, reading: everything))
        #expect(await !isTold(of: { store.becameActive() }, reading: everything))
    }

    @Test func oneIdHasOneObjectAndAMachineThatWentKeepsWhatItSaidLast() async throws {
        _ = store.change(one.id, to: .sample("Uno", host: "elsewhere.example"))

        #expect(store.machine(one.id) === one)
        #expect(store.machines.first === one)
        #expect(await eventually { bench.ssh.held == 2 })

        store.remove(one.id)

        #expect(store.machine(one.id) == nil)
        #expect(store.machines == [two])

        // Whatever is asked for it afterwards changes nothing it says.
        store.tryAgain(one.id)
        store.trust(HostKeyQuestion(machine: one.id, shown: HostKey(kind: "ED25519", fingerprint: "SHA256:x"), command: ""))
        _ = store.change(one.id, to: .sample("Eins"))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(one.name == "Uno")
        #expect(one.host == "elsewhere.example")
        #expect(one.standing == .connecting(.reaching))
    }

    @Test func identityIsAskedAwayFromTheMainActor() async {
        let machines = store.machines
        let said = await Task.detached { (machines.map(\.id), machines == machines, machines.first == machines.last) }.value

        #expect(said.0 == [one.id, two.id])
        #expect(said.1)
        #expect(!said.2)
    }

    @Test func theKeyAndTheStorageTellTheirOwnReaders() async {
        let renew = {
            store.makeNewPhoneKey()
            await store.whenTheKeychainIsQuiet()
        }

        #expect(await isTold(of: renew, reading: { _ = store.phoneKey }))
        #expect(await !isTold(of: renew, reading: { _ = (store.storage, store.machines, one.name) }))

        bench.files.failsToWrite = true

        #expect(await isTold(of: { _ = store.change(one.id, to: .sample("Uno", host: "one.example")) }, reading: { _ = store.storage }))
        #expect(store.storage == .notSaved)
        #expect(await !isTold(of: { _ = store.change(one.id, to: .sample("One", host: "one.example")) }, reading: { _ = store.storage }))
    }

    // MARK: Sending from inside a change

    /// `add` answers by looking at the list after it sent. From inside a change it is taken only once the objects
    /// are written, so it cannot say yet, and answers `nil` although the machine is added.
    @Test func addingFromInsideAChangeAddsAndCannotSaySo() async throws {
        let answer = Answer()

        withObservationTracking {
            _ = one.standing
        } onChange: {
            MainActor.assumeIsolated {
                answer.id = store.add(.sample("Three", host: "three.example"))
                answer.wasAsked = true
            }
        }

        await endLogin(.loggedIn)

        #expect(answer.wasAsked)
        #expect(answer.id == nil)
        #expect(store.newMachine?.name == "Three")
    }

    private final class Answer {
        var id: Machine.ID?
        var wasAsked = false
    }

    /// A screen that acts on a change in the same moment, as an `onChange` does: the
    /// store is told to do something while it writes its objects.
    @Test func whatIsSentWhileTheObjectsAreWrittenIsTakenAfterThemAndShown() async throws {
        let key = SSHHostKey.fresh()

        // The moment the question appears, the other machine is removed and this one asked again.
        withObservationTracking {
            _ = one.hostKeyQuestion
        } onChange: {
            MainActor.assumeIsolated {
                // Observation tells before the value is there: what is sent now is sent from inside the writing.
                store.remove(two.id)
                store.tryAgain(one.id)
            }
        }

        bench.ssh.answer(.trouble(.unknownHostKey(key)))

        #expect(await eventually { store.machines.count == 1 })

        // What the objects say is what the state says, and nothing older was written over it.
        #expect(store.machines == [one])
        #expect(store.machine(two.id) == nil)
        #expect(one.standing == .connecting(.reaching))
        #expect(one.hostKeyQuestion == nil)
        #expect(store.state.connections.records[two.id] == nil)
        var maker = ShownMaker()
        let shown = maker.make(store.state).shown

        #expect(shown.machines[one.id]?.standing == one.standing)
        #expect(shown.order == store.machines.map(\.id))
    }
}
