//
//  StoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// The store as a screen uses it, on played files, keychain and machines.
@MainActor
struct StoreTests {
    /// A machine that shows one host key and takes the key of whoever logs in.
    private static func machine(showing key: SSHHostKey) -> FakeSSHConnector {
        FakeSSHConnector { server in
            guard let kept = server.hostKey else {
                return .trouble(.unknownHostKey(key))
            }

            return kept == key ? .loggedIn : .trouble(.otherHostKey(shown: key, kept: kept))
        }
    }

    /// Adds a machine and hands back its object.
    private func added(_ draft: MachineDraft, to store: ZuttoStore) throws -> Machine {
        let id = try #require(store.addAndSave(draft))

        return try #require(store.machine(id))
    }

    @Test func aNewStoreHasAKeyAndNoMachine() async throws {
        let bench = Bench()
        let store = await bench.store()

        #expect(store.storage == .ready)
        #expect(store.machines.isEmpty)

        guard case .ready(let line) = store.phoneKey else {
            Issue.record("the key is \(store.phoneKey)")

            return
        }

        #expect(line.hasPrefix("ecdsa-sha2-nistp256 AAAA"))
        #expect(line.hasSuffix(" Zutto on Test iPhone, 2026-12-24"))
        #expect(bench.keychain.items[.phoneKey] != nil)
        #expect(store.state.machines.installation == Bench.id(1).uuidString)
        #expect(bench.files.files.isEmpty)
    }

    @Test func aMachineIsAddedAskedAboutItsHostKeyTrustedAndConnected() async throws {
        let key = SSHHostKey.fresh()
        let bench = Bench(ssh: Self.machine(showing: key))
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        // It is in the list when `add` returns, connecting.
        #expect(store.machines == [machine])
        #expect(machine.name == "Workshop")
        #expect(machine.standing == .connecting(.reaching))
        #expect(machine.hostKey == nil)
        #expect(bench.files.files[.machines] != nil)

        #expect(await eventually { machine.hostKeyQuestion != nil })

        let question = try #require(machine.hostKeyQuestion)

        #expect(machine.standing == .troubled(Trouble(.hostKeyUnknown)))
        #expect(question.machine == id)
        #expect(question.shown == HostKey(kind: "ECDSA", fingerprint: key.fingerprint))
        #expect(question.command == "ssh-keygen -lf /etc/ssh/ssh_host_ecdsa_key.pub")

        // No login was asked with a key the person did not trust.
        #expect(bench.ssh.asked.map(\.hostKey) == [nil])

        store.trust(question)

        #expect(machine.hostKeyQuestion == nil)
        #expect(machine.hostKey == question.shown)
        #expect(machine.standing == .connecting(.reaching))

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.map(\.hostKey) == [nil, key])
        #expect(bench.ssh.asked.last == SSHServer(host: "workshop.example", port: 22, user: "me", hostKey: key))
        #expect(store.storage == .ready)

        // The connection is kept.
        #expect(bench.ssh.links.map(\.isClosed) == [false])
    }

    // MARK: Adding and changing

    @Test func addingTwiceQuicklyAddsOnce() async throws {
        let bench = Bench()
        let store = await bench.store()

        // A second tap on Add, before anything of the first came back.
        let first = store.addAndSave(.sample())
        let second = store.addAndSave(.sample())

        #expect(first != nil)
        #expect(second == nil)
        #expect(store.machines.map(\.name) == ["Workshop"])
        #expect(bench.files.writes[.machines] == 1)
        #expect(store.problems(in: .sample()) == [.name: .nameTaken, .host: .alreadyListed])

        // One login is asked, and no second one after it.
        #expect(await eventually { bench.ssh.held == 1 })

        try await Task.sleep(for: .milliseconds(50))

        #expect(bench.ssh.asked.count == 1)
        #expect(store.problems(in: .sample(), editing: first).isEmpty)
    }

    @Test func twoMachinesAddedQuicklyAreBothLoggedInToAtOnce() async throws {
        let bench = Bench()
        let store = await bench.store()
        let one = try #require(store.addAndSave(.sample("One", host: "one.example")))
        let two = try #require(store.addAndSave(.sample("Two", host: "two.example")))

        #expect(one != two)
        #expect(store.machines.map(\.id) == [one, two])
        #expect(await eventually { bench.ssh.held == 2 })
        #expect(bench.ssh.asked.map(\.host) == ["one.example", "two.example"])
    }

    @Test func whatWillNotDoIsNeitherAddedNorChanged() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        #expect(store.addAndSave(MachineDraft()) == nil)
        #expect(store.addAndSave(.sample("Attic", port: "0")) == nil)
        #expect(store.addAndSave(.sample("Attic")) == nil)
        #expect(store.problems(in: .sample("Attic")) == [.host: .alreadyListed])
        #expect(!store.change(id, to: .sample("Workshop", host: "a b")))
        #expect(!store.change(Bench.machineID(99), to: .sample("Attic")))
        #expect(store.change(id, to: .sample("Workshop")))
        #expect(store.machines.map(\.name) == ["Workshop"])
        #expect(bench.files.writes[.machines] == 1)
    }

    @Test func aMachineChangedDuringItsLoginIsLoggedInToAnewAndTheOldAnswerIsDropped() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(store.change(id, to: .sample(host: "cellar.example", port: "2222", user: "zoë")))

        // The login to where it was is given up, and one to where it is now is asked.
        #expect(machine.host == "cellar.example")
        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.asked.count == 2 && bench.ssh.held == 1 })
        #expect(bench.ssh.asked.last == SSHServer(host: "cellar.example", port: 2222, user: "zoë", hostKey: nil))

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.count == 2)
    }

    @Test func aNewNameAloneAsksTheMachineNothing() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })
        #expect(store.change(id, to: .sample("Bench", system: .mac)))
        #expect(machine.name == "Bench")
        #expect(machine.system == .mac)
        #expect(machine.standing == .troubled(Trouble(.loginRefused)))
        #expect(bench.ssh.asked.count == 1)
        #expect(MachineDraft(machine) == .sample("Bench", system: .mac))
    }

    @Test func aMachineRemovedDuringItsLoginIsGoneAndItsLoginGivenUp() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        store.remove(id)

        #expect(store.machines.isEmpty)
        #expect(store.machine(id) == nil)
        #expect(await eventually { bench.ssh.held == 0 })
        #expect(store.state.connections.records.isEmpty)

        // Its object says what it said last, whatever is still asked for it.
        store.tryAgain(id)

        try await Task.sleep(for: .milliseconds(50))

        #expect(machine.standing == .connecting(.reaching))
        #expect(bench.ssh.asked.count == 1)
        #expect(store.state.connections.records.isEmpty)
    }

    // MARK: Host keys

    @Test func trustingWithAnOldQuestionDoesNothing() async throws {
        let first = SSHHostKey.fresh()
        let second = SSHHostKey.fresh()
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        bench.ssh.answer(.trouble(.unknownHostKey(first)))

        #expect(await eventually { machine.hostKeyQuestion != nil })

        let old = try #require(machine.hostKeyQuestion)

        // The machine shows another key at the next try, while the first question is still on a screen.
        store.tryAgain(id)
        bench.ssh.answer(.trouble(.unknownHostKey(second)))

        #expect(await eventually { machine.hostKeyQuestion != nil && machine.hostKeyQuestion != old })

        store.trust(old)

        #expect(machine.hostKey == nil)
        #expect(machine.hostKeyQuestion?.shown.fingerprint == second.fingerprint)
        #expect(bench.ssh.asked.count == 2)
        #expect(bench.files.files[.knownHosts] == nil)

        // And a question about a machine that asks nothing, or is gone, does nothing either.
        let question = try #require(machine.hostKeyQuestion)

        store.trust(question)

        #expect(machine.hostKey == question.shown)
        #expect(await eventually { bench.ssh.asked.count == 3 })
        #expect(bench.ssh.asked.last?.hostKey == second)

        store.trust(question)
        store.trust(HostKeyQuestion(machine: Bench.machineID(99), shown: question.shown, command: question.command))

        #expect(bench.ssh.asked.count == 3)
    }

    @Test func aChangedHostKeyIsShownBesideTheTrustedOneAndNothingTrustsIt() async throws {
        let shown = SSHHostKey.fresh()
        let kept = KnownHost(host: "workshop.example", port: 22, key: SSHHostKey.golden.line)
        let bench = Bench(
            files: [
                .machines: try KeptFormat.bytes(of: MachinesFile([.sample(7)])),
                .knownHosts: try KeptFormat.bytes(of: KnownHostsFile([kept])),
            ],
            ssh: FakeSSHConnector { server in
                .trouble(server.hostKey.map { .otherHostKey(shown: shown, kept: $0) } ?? .unknownHostKey(shown))
            }
        )
        let store = await bench.store()
        let machine = try #require(store.machine(Bench.machineID(7)))

        #expect(machine.hostKey == HostKey(kind: "ED25519", fingerprint: SSHHostKey.golden.fingerprint))
        #expect(await eventually { machine.changedHostKey != nil })
        #expect(machine.changedHostKey == HostKey(kind: "ECDSA", fingerprint: shown.fingerprint))
        #expect(machine.hostKeyQuestion == nil)
        #expect(bench.ssh.asked.map(\.hostKey) == [.golden])

        guard case .troubled(let trouble) = machine.standing else {
            Issue.record("it stands as \(machine.standing)")

            return
        }

        #expect(trouble.kind == .hostKeyChanged)
        #expect(trouble.stage == .hostKey)
        #expect(trouble.remedy == .compareHostKey)
        #expect(String(localized: trouble.explanation) == "The machine shows another host key than the trusted one. If it was set up anew, remove it here and add it again.")

        // There is no question to trust, and one made up for the key it shows does nothing.
        store.trust(HostKeyQuestion(machine: machine.id, showing: shown.line))

        #expect(machine.hostKey?.kind == "ED25519")
        #expect(bench.files.writes[.knownHosts] == nil)

        // A machine that was set up anew is removed and added: its old key goes with it.
        store.remove(machine.id)

        #expect(store.state.machines.hosts.isEmpty)
        #expect(bench.files.files[.knownHosts] == (try KeptFormat.bytes(of: KnownHostsFile([]))))

        let again = try added(.sample(), to: store)

        #expect(await eventually { again.hostKeyQuestion != nil })
        #expect(again.changedHostKey == nil)
    }

    /// Two entries at one place, as two users of one machine. The second one's login was asked while no key was
    /// kept, and ends after the first one's key was trusted.
    private func twoUsers(of bench: Bench, in store: ZuttoStore, whoseSecondLoginShows second: SSHHostKey, afterTrusting first: SSHHostKey) async throws -> (Machine, Machine) {
        let one = try added(.sample("As me"), to: store)
        let two = try added(.sample("As root", user: "root"), to: store)

        #expect(await eventually { bench.ssh.held == 2 })

        bench.ssh.answer(.trouble(.unknownHostKey(first)))

        #expect(await eventually { one.hostKeyQuestion != nil })

        store.trust(try #require(one.hostKeyQuestion))

        #expect(one.hostKey == HostKey(line: first.line))
        #expect(two.hostKey == one.hostKey)
        #expect(await eventually { bench.ssh.asked.count == 3 && bench.ssh.held == 2 })

        // The login that was asked without a key is answered only now: it is the one held longest.
        bench.ssh.answer(.trouble(.unknownHostKey(second)))

        return (one, two)
    }

    @Test func aLoginAskedBeforeAKeyWasTrustedIsAskedAgainWithIt() async throws {
        let key = SSHHostKey.fresh()
        let bench = Bench()
        let store = await bench.store()
        let (_, two) = try await twoUsers(of: bench, in: store, whoseSecondLoginShows: key, afterTrusting: key)

        // It showed the key that is trusted by now: no question, and it is logged in to with that key.
        #expect(await eventually { bench.ssh.asked.count == 4 })
        #expect(bench.ssh.asked.last == SSHServer(host: "workshop.example", port: 22, user: "root", hostKey: key))
        #expect(two.hostKeyQuestion == nil)
        #expect(two.standing == .connecting(.reaching))

        bench.ssh.answerNewest(.loggedIn)

        #expect(await eventually { two.standing == .connected })
        #expect(store.state.machines.hosts == [KnownHost(host: "workshop.example", port: 22, key: key.line)])
    }

    @Test func aKeptHostKeyIsNeverReplacedThroughAQuestion() async throws {
        let trusted = SSHHostKey.fresh()
        let other = SSHHostKey.fresh()
        let bench = Bench()
        let store = await bench.store()
        let (one, two) = try await twoUsers(of: bench, in: store, whoseSecondLoginShows: other, afterTrusting: trusted)

        // It showed another key than the one trusted by now. That is no question to answer: it is asked again
        // with the kept key, and the other key is refused as changed.
        #expect(await eventually { bench.ssh.asked.count == 4 })
        #expect(bench.ssh.asked.last?.hostKey == trusted)
        #expect(two.hostKeyQuestion == nil)

        bench.ssh.answerNewest(.trouble(.otherHostKey(shown: other, kept: trusted)))

        #expect(await eventually { two.changedHostKey != nil })
        #expect(two.standing == .troubled(Trouble(.hostKeyChanged)))
        #expect(two.changedHostKey == HostKey(line: other.line))
        #expect(two.hostKeyQuestion == nil)
        #expect(two.hostKey == HostKey(line: trusted.line))

        // And a question about the other key, made up or left on a screen, trusts nothing.
        store.trust(HostKeyQuestion(machine: two.id, showing: other.line))
        store.trust(HostKeyQuestion(machine: one.id, showing: other.line))

        #expect(store.state.machines.hosts == [KnownHost(host: "workshop.example", port: 22, key: trusted.line)])
        #expect(bench.files.files[.knownHosts] == (try KeptFormat.bytes(of: KnownHostsFile(store.state.machines.hosts))))
        #expect(bench.files.writes[.knownHosts] == 1)
    }

    // MARK: Troubles

    @Test(arguments: LoginEndTests.rows)
    func aLoginThatFailsIsTheMachinesStanding(row: LoginEndTests.Row) async throws {
        let bench = Bench()
        let store = await bench.store()
        let machine = try added(.sample(), to: store)

        bench.ssh.answer(.trouble(row.trouble))

        #expect(await eventually { machine.standing != .connecting(.reaching) })

        guard case .troubled(let trouble) = machine.standing else {
            Issue.record("it stands as \(machine.standing)")

            return
        }

        #expect(trouble.kind == row.kind)
        #expect(trouble.stage == row.stage)
        #expect(trouble.remedy == row.remedy)
        #expect(String(localized: trouble.explanation) == row.sentence)
        #expect(bench.ssh.asked.count == 1)
    }

    @Test func tryingAgainAsksTheMachineOnceMore() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        // While a login is under way, that is the try.
        store.tryAgain(id)

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 1)

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        store.tryAgain(id)

        #expect(machine.standing == .connecting(.reaching))

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.count == 2)

        // One that is connected is asked whether it still answers, on the link there is.
        let link = try #require(bench.ssh.links.last)

        store.tryAgain(id)

        #expect(machine.standing == .connected)
        #expect(await eventually { link.proofs == [.seconds(3)] })

        link.prove(true)

        #expect(await eventually { store.state.connections.records[id]?.phase == .open })
        #expect(bench.ssh.asked.count == 2)
        #expect(!link.isClosed)
    }

    /// A login the network cancelled, though nobody here gave it up, says nothing of
    /// the machine: its connection is as one that was not asked yet. Whoever follows
    /// the machine's agent was told that it got no connection, shows that, and tries
    /// again after its wait, as with any machine that was not reached.
    @Test func aLoginThatWasCancelledIsTriedAgainAsOneThatWasNotReached() async throws {
        let bench = Bench()
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))
        let machine = try #require(store.machine(id))

        bench.ssh.answer(.trouble(.cancelled))

        #expect(await eventually { machine.standing == .troubled(Trouble(.connectionLost, isTriedAgain: true)) })
        #expect(store.state.connections.records[id] == ConnectionRecord(number: 1))
        #expect(bench.ssh.asked.count == 1)
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) && bench.timing.waiting == 1 })

        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { bench.ssh.asked.count == 2 })
    }

    // MARK: What is kept

    @Test func whatWasKeptIsThereAtTheNextLaunch() async throws {
        let key = SSHHostKey.fresh()
        let bench = Bench(ssh: Self.machine(showing: key))
        let first = await bench.store()
        let id = try #require(first.addAndSave(.sample()))
        let machine = try #require(first.machine(id))

        #expect(await eventually { machine.hostKeyQuestion != nil })

        first.trust(try #require(machine.hostKeyQuestion))

        #expect(await eventually { machine.standing == .connected })

        let second = await bench.store()
        let again = try #require(second.machine(id))

        #expect(second.storage == .ready)
        #expect(second.phoneKey == first.phoneKey)
        #expect(second.state.machines.installation == first.state.machines.installation)
        #expect(second.machines.map(\.name) == ["Workshop"])
        #expect(again.hostKey == machine.hostKey)
        #expect(await eventually { again.standing == .connected })
        #expect(bench.keys.made == 1)
    }

    @Test func aChangeThatCannotBeWrittenIsShownAndWrittenWithTheNextOne() async throws {
        let bench = Bench()
        let store = await bench.store()

        bench.files.failsToWrite = true

        let id = try #require(store.addAndSave(.sample()))

        #expect(store.machines.map(\.name) == ["Workshop"])
        #expect(store.storage == .notSaved)
        #expect(bench.files.files.isEmpty)

        bench.files.failsToWrite = false

        #expect(store.change(id, to: .sample("Bench")))
        #expect(store.storage == .ready)
        #expect(bench.files.files[.machines] == (try KeptFormat.bytes(of: MachinesFile([.sample(2, name: "Bench")]))))
    }

    @Test func aChangeThatCouldNotBeWrittenIsWrittenWhenTheAppIsInFrontAgain() async throws {
        let bench = Bench()
        let store = await bench.store()

        bench.files.failsToWrite = true

        #expect(store.addAndSave(.sample()) != nil)
        #expect(store.storage == .notSaved)

        bench.files.failsToWrite = false
        store.becameActive()

        #expect(store.storage == .ready)
        #expect(bench.files.files[.machines] == (try KeptFormat.bytes(of: MachinesFile([.sample(2)]))))
    }

    @Test func aListThePhoneDoesNotHandOutNowIsReadAgainAndNeverSetAside() async throws {
        let bench = Bench(files: [.machines: Golden.machines, .knownHosts: Golden.knownHosts])

        bench.files.closed = [.machines, .knownHosts]

        let store = await bench.store()

        // It is not said to be unreadable, which would offer to start over.
        #expect(store.storage == .notReadableNow)
        #expect(store.machines.isEmpty)
        #expect(store.addAndSave(.sample()) == nil)
        #expect(bench.ssh.asked.isEmpty)

        // Starting over all the same sets nothing aside: it reads again.
        store.startOver()

        #expect(store.storage == .notReadableNow)
        #expect(bench.files.setAside.isEmpty)
        #expect(bench.files.files == [.machines: Golden.machines, .knownHosts: Golden.knownHosts])
        #expect(bench.files.writes.isEmpty)

        // Once the phone hands it out, the list is there, by the next time in front or by starting over.
        bench.files.closed = [.knownHosts]
        store.becameActive()

        #expect(store.storage == .notReadableNow)

        bench.files.closed = []
        store.startOver()

        #expect(store.storage == .ready)
        #expect(store.machines.map(\.name) == Golden.records.map(\.name))
        #expect(bench.files.setAside.isEmpty)
        #expect(await eventually { bench.ssh.asked.count == 2 })
    }

    @Test(arguments: [#"{"format":2,"machines":[]}"#, "{"])
    func aListThatCannotBeReadIsNeverWrittenOverUntilThePersonStartsOver(file: String) async throws {
        let unreadable = Data(file.utf8)
        let bench = Bench(files: [.machines: unreadable, .knownHosts: Golden.knownHosts])
        let store = await bench.store()

        #expect(store.storage == .unreadable(isFromANewerApp: file.contains("2")))
        #expect(store.machines.isEmpty)
        #expect(store.addAndSave(.sample()) == nil)
        #expect(!store.change(Bench.machineID(1), to: .sample()))
        #expect(bench.files.files == [.machines: unreadable, .knownHosts: Golden.knownHosts])
        #expect(bench.files.writes.isEmpty)

        store.startOver()

        // It is set aside and not deleted, and the list begins anew.
        #expect(store.storage == .ready)
        #expect(bench.files.setAside.map(\.file) == [.machines])
        #expect(bench.files.setAside.map(\.data) == [unreadable])
        #expect(bench.files.files == [.knownHosts: Golden.knownHosts])

        #expect(store.addAndSave(.sample()) != nil)
        #expect(store.machines.map(\.name) == ["Workshop"])
        #expect(store.storage == .ready)

        // The host key that could be read all along is the new machine's.
        #expect(store.machines.first?.hostKey?.kind == "ED25519")
    }

    @Test func hostKeysThatCannotBeReadHideTheMachinesUntilThePersonStartsOver() async throws {
        let bench = Bench(files: [.machines: Golden.machines, .knownHosts: Data("{".utf8)])
        let store = await bench.store()

        #expect(store.storage == .unreadable(isFromANewerApp: false))
        #expect(store.machines.isEmpty)
        #expect(bench.ssh.asked.isEmpty)

        store.startOver()

        #expect(store.storage == .ready)
        #expect(store.machines.map(\.name) == Golden.records.map(\.name))
        #expect(store.machines.allSatisfy { $0.hostKey == nil })
        #expect(await eventually { bench.ssh.asked.count == 2 })
        #expect(bench.files.files[.machines] == Golden.machines)
        #expect(bench.files.setAside.map(\.file) == [.knownHosts])
    }

    @Test func startingOverWhereNothingCanBeSetAsideLeavesItAsItIs() async {
        let bench = Bench(files: [.machines: Data("{".utf8)])
        let store = await bench.store()

        bench.files.failsToSetAside = true
        store.startOver()

        #expect(store.storage == .unreadable(isFromANewerApp: false))
        #expect(bench.files.files == [.machines: Data("{".utf8)])
        #expect(store.addAndSave(.sample()) == nil)
    }

    // MARK: The phone's key

    @Test func aStoreThatIsMadeReadsTheListAtOnceAndAsksNoMachineUntilTheAppIsInFront() async throws {
        let bench = Bench(files: [.machines: Golden.machines, .knownHosts: Golden.knownHosts], keychain: [.phoneKey: Golden.phoneKey])
        let store = bench.madeStore()

        // The list is there for the first screen. The key is not read yet, and is neither ready nor unusable.
        #expect(store.storage == .ready)
        #expect(store.machines.map(\.name) == Golden.records.map(\.name))
        #expect(store.machines.first?.hostKey?.kind == "ED25519")
        #expect(store.machines.allSatisfy { $0.standing == .connecting(.reaching) })
        #expect(store.phoneKey == .making)

        await store.whenTheKeychainIsQuiet()

        #expect(store.phoneKey == .ready(line: Golden.keyLine))

        try await Task.sleep(for: .milliseconds(50))

        #expect(bench.ssh.asked.isEmpty)

        // In front, each machine is logged in to, once.
        store.becameActive()
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 2 })

        try await Task.sleep(for: .milliseconds(50))

        #expect(bench.ssh.asked.map(\.host) == ["workshop.example", "fd00::2"])
        #expect(bench.ssh.asked.map(\.hostKey) == [.golden, nil])
    }

    @Test func theAppInFrontBeforeTheKeyIsReadLogsInOnceItIs() async throws {
        let bench = Bench(files: [.machines: Golden.machines], keychain: [.phoneKey: Golden.phoneKey])
        let store = bench.madeStore()

        store.becameActive()

        #expect(store.phoneKey == .making)
        #expect(bench.ssh.asked.isEmpty)
        #expect(await eventually(within: .seconds(20)) { bench.ssh.held == 2 })
        #expect(store.phoneKey == .ready(line: Golden.keyLine))
    }

    @Test func aKeychainThatIsClosedHasNoKeyMadeAndIsReadAgainWhenTheAppIsInFront() async throws {
        let bench = Bench(files: [.machines: Golden.machines], keychain: [.phoneKey: Golden.phoneKey, .installation: Golden.installation])

        bench.keychain.isClosed = true

        let store = await bench.store()
        let machine = try #require(store.machines.first)

        // It is neither ready nor unusable, no key was made, and no machine is asked anything.
        #expect(store.phoneKey == .making)
        #expect(bench.keys.made == 0)
        #expect(bench.keychain.items == [.phoneKey: Golden.phoneKey, .installation: Golden.installation])
        #expect(store.state.machines.installation == nil)
        #expect(machine.standing == .connecting(.reaching))

        store.tryAgain(machine.id)
        store.makeNewPhoneKey()
        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        #expect(store.phoneKey == .making)
        #expect(bench.ssh.asked.isEmpty)
        #expect(bench.keys.made == 0)

        // The phone is unlocked: the key that was there all along is read, and logs in.
        bench.keychain.isClosed = false
        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        #expect(store.phoneKey == .ready(line: Golden.keyLine))
        #expect(store.state.machines.installation == Golden.installationID)
        #expect(bench.keys.made == 0)
        #expect(await eventually { bench.ssh.asked.count == 2 })
        #expect(Golden.keyLine.hasPrefix(try #require(bench.ssh.keys.first) + " "))
    }

    @Test func aKeyThatIsThereAfterANewInstallIsUsedAndOneThatIsNotIsMade() async {
        let kept = Bench(keychain: [.phoneKey: Golden.phoneKey, .installation: Golden.installation])
        let fresh = Bench()

        #expect(await kept.store().phoneKey == .ready(line: Golden.keyLine))
        #expect(kept.keys.made == 0)
        #expect(kept.keychain.items[.phoneKey] == Golden.phoneKey)

        guard case .ready = await fresh.store().phoneKey else {
            Issue.record("no key was made")

            return
        }

        #expect(fresh.keys.made == 1)
        #expect(fresh.keychain.items[.phoneKey] != nil)
    }

    /// A phone that is locked just as its first key is made: nothing is kept, and that
    /// is not a key of no use. The next time in front makes it.
    @Test func aKeyThatCouldNotBeMadeOrKeptNowIsMadeTheNextTimeInFront() async throws {
        for locked in ["the chip", "the keychain"] {
            let bench = Bench(files: [.machines: Golden.machines])

            if locked == "the chip" {
                bench.keys.makes = .notNow
            } else {
                bench.keychain.failsToWrite = true
            }

            let store = await bench.store()

            #expect(store.phoneKey == .making, "\(locked)")
            #expect(store.machines.allSatisfy { $0.standing == .connecting(.reaching) })
            #expect(bench.keychain.items[.phoneKey] == nil)

            bench.keys.makes = .made(kind: .software, key: Data())
            bench.keychain.failsToWrite = false
            store.becameActive()
            await store.whenTheKeychainIsQuiet()

            guard case .ready = store.phoneKey else {
                Issue.record("the key is \(store.phoneKey) after \(locked) was locked")

                return
            }

            #expect(bench.keychain.items[.phoneKey] != nil)
            #expect(await eventually { bench.ssh.asked.count == 2 })
        }
    }

    /// A new key that the keychain did not keep leaves the old one there. Nothing is left "connecting" until the
    /// app is left and opened: the person's next try, or asking for a key again, asks the keychain.
    @Test(arguments: ["trying a machine again", "asking for a key again"])
    func aNewKeyThatWasNotKeptIsAskedForAgainByThePersonsNextStep(step: String) async throws {
        let bench = Bench(files: [.machines: Golden.machines], keychain: [.phoneKey: Golden.phoneKey, .installation: Golden.installation])
        let store = await bench.store()
        let machine = try #require(store.machines.first)

        #expect(await eventually { bench.ssh.held == 2 })

        bench.keychain.failsToWrite = true
        store.makeNewPhoneKey()
        await store.whenTheKeychainIsQuiet()

        // The logins with the old key were given up, and no machine is asked while there is no key to ask with.
        #expect(store.phoneKey == .making)
        #expect(machine.standing == .connecting(.reaching))
        #expect(bench.ssh.held == 0)
        #expect(bench.keychain.items[.phoneKey] == Golden.phoneKey)

        if step == "trying a machine again" {
            store.tryAgain(machine.id)
        } else {
            store.makeNewPhoneKey()
        }

        await store.whenTheKeychainIsQuiet()

        // The keychain still has the key from before, and the machines are asked with it.
        #expect(store.phoneKey == .ready(line: Golden.keyLine))
        #expect(bench.keys.made == 1)
        #expect(await eventually { bench.ssh.asked.count == 4 && bench.ssh.held == 2 })
        #expect(Golden.keyLine.hasPrefix(try #require(bench.ssh.keys.last) + " "))
    }

    @Test func aPhoneThatMakesNoKeyStopsEveryMachineBeforeItIsReached() async throws {
        let bench = Bench(files: [.machines: Golden.machines])

        bench.keys.makes = .never

        let store = await bench.store()

        #expect(store.phoneKey == .unusable)
        #expect(store.machines.allSatisfy { $0.standing == .troubled(Trouble(.phoneKeyUnusable, at: .reaching)) })
        #expect(bench.ssh.asked.isEmpty)

        // Trying again asks the machine nothing either.
        store.tryAgain(try #require(store.machines.first).id)

        try await Task.sleep(for: .milliseconds(50))

        #expect(bench.ssh.asked.isEmpty)
    }

    @Test func aKeyThisPhoneCannotUseStopsEveryMachineUntilAnotherIsMade() async throws {
        let bench = Bench(files: [.machines: Golden.machines], keychain: [.phoneKey: Golden.phoneKey])

        bench.keys.usesNone = true

        let store = await bench.store()
        let machine = try #require(store.machines.first)

        #expect(store.phoneKey == .unusable)
        #expect(machine.standing == .troubled(Trouble(.phoneKeyUnusable, at: .reaching)))
        #expect(bench.ssh.asked.isEmpty)
        #expect(bench.keychain.items[.phoneKey] == Golden.phoneKey)

        // It is not read again by itself: only the person asks for another.
        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        #expect(store.phoneKey == .unusable)
        #expect(bench.keychain.items[.phoneKey] == Golden.phoneKey)

        bench.keys.usesNone = false
        store.makeNewPhoneKey()

        #expect(store.phoneKey == .making)
        #expect(machine.standing == .connecting(.reaching))

        await store.whenTheKeychainIsQuiet()

        guard case .ready(let line) = store.phoneKey else {
            Issue.record("the key is \(store.phoneKey)")

            return
        }

        #expect(line != Golden.keyLine)
        #expect(await eventually { bench.ssh.asked.count == 2 })
        #expect(line.hasPrefix(try #require(bench.ssh.keys.last) + " "))
    }

    @Test func aNewKeyGivesUpTheLoginsWithTheOldOneAndAsksEveryMachineAnew() async throws {
        let key = SSHHostKey.fresh()
        let bench = Bench()
        let store = await bench.store()
        let taken = try added(.sample("Taken", host: "taken.example"), to: store)
        let asked = try added(.sample("Asked", host: "asked.example"), to: store)
        let held = try added(.sample("Held", host: "held.example"), to: store)

        bench.ssh.answer(.loggedIn)
        bench.ssh.answer(.trouble(.unknownHostKey(key)))

        #expect(await eventually { taken.standing == .connected && asked.hostKeyQuestion != nil && bench.ssh.held == 1 })

        let before = store.phoneKey

        store.makeNewPhoneKey()
        await store.whenTheKeychainIsQuiet()

        // The login that was under way with the old key is given up. The machine that
        // waits for its host key was asked for no login, and is asked for none now.
        #expect(store.phoneKey != before)
        #expect(taken.standing == .connecting(.reaching))
        #expect(held.standing == .connecting(.reaching))
        #expect(asked.hostKeyQuestion != nil)
        #expect(await eventually { bench.ssh.asked.count == 5 && bench.ssh.held == 2 })
        #expect(bench.ssh.asked.suffix(2).map(\.host) == ["taken.example", "held.example"])
        #expect(Set(bench.ssh.keys.prefix(3)).count == 1)
        #expect(Set(bench.ssh.keys.suffix(2)).count == 1)
        #expect(bench.ssh.keys[3] != bench.ssh.keys[0])
    }

    // MARK: A store that goes

    @Test func aStoreThatIsDroppedLeavesNoLoginRunning() async throws {
        let bench = Bench()
        var store: ZuttoStore? = await bench.store()

        _ = store?.addAndSave(.sample("One", host: "one.example"))
        _ = store?.addAndSave(.sample("Two", host: "two.example"))

        #expect(await eventually { bench.ssh.held == 2 })

        weak let dropped = store

        store = nil

        #expect(dropped == nil)
        #expect(await eventually { bench.ssh.held == 0 })
        #expect(bench.ssh.asked.count == 2)
        #expect(bench.ssh.links.isEmpty)
    }
}
