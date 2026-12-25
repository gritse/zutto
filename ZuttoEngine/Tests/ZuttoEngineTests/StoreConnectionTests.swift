//
//  StoreConnectionTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// A machine's connection through the store, on played machines: what the state
/// holds of it, what a screen is told meanwhile, and what the store's own changes,
/// a machine that is edited or removed and another key of the phone's, do to it.
@MainActor
struct StoreConnectionTests {
    private let bench = Bench()

    /// A store with the app in front and one machine that is connected.
    private func connected() async throws -> (store: ZuttoStore, machine: Machine, link: FakeSSHLink) {
        let store = await bench.store()
        let id = try #require(store.add(.sample()))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })

        return (store, machine, try #require(bench.ssh.links.last))
    }

    private func record(of machine: Machine, in store: ZuttoStore) -> ConnectionRecord? {
        store.state.connections.records[machine.id]
    }

    // MARK: Connected

    /// Until something rides the connection, a machine stays connected when its link
    /// is let go after half a minute: nothing went wrong, and nothing is made in its
    /// place until somebody asks.
    @Test func aMachineWhoseLinkWasLetGoStaysConnected() async throws {
        let (store, machine, link) = try await connected()

        #expect(await eventually { bench.timing.waiting == 1 })

        bench.timing.elapse(.seconds(30))

        #expect(await eventually { record(of: machine, in: store)?.phase == .resting })
        #expect(link.isClosed)
        #expect(machine.standing == .connected)
        #expect(machine.connectionShown == ConnectionShown(number: 1, phase: "resting", isThere: true))

        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        // The person's try makes the link again.
        store.tryAgain(machine.id)

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(record(of: machine, in: store) == ConnectionRecord(number: 1, phase: .open))
    }

    /// While the link is there, its end by the machine is a trouble at once.
    @Test func aLinkTheMachineEndsIsATrouble() async throws {
        let (store, machine, link) = try await connected()

        link.tell(.ended(.machineClosed))

        #expect(await eventually { machine.standing == .troubled(Trouble(.connectionLost)) })
        #expect(record(of: machine, in: store)?.phase == .failed(.ended(.machineClosed)))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
    }

    /// A doubt of whoever rides the link is in the state while it is proven, and the
    /// machine stays connected through it.
    @Test func aDoubtIsInTheStateAndEndsNothing() async throws {
        let (store, machine, link) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        #expect(await asker.whenOpen() == nil)

        asker.doubt()

        #expect(record(of: machine, in: store)?.phase == .doubted)
        #expect(machine.standing == .connected)
        #expect(machine.connectionShown.phase == "doubted")

        link.prove(true)

        #expect(await eventually { record(of: machine, in: store)?.phase == .open })

        asker.doubt()
        link.prove(false)

        #expect(await eventually { machine.standing == .troubled(Trouble(.noAnswer)) })
        #expect(record(of: machine, in: store)?.phase == .unproven)
    }

    /// A program the machine did not run has its place in the record, as `ZuttoSSH`
    /// said it, beside a link that is as it was; it goes when a program runs, and
    /// when a link opens.
    @Test func aProgramThatWasNotRunIsInTheRecord() async throws {
        let (store, machine, link) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        #expect(await asker.whenOpen() == nil)

        link.willRun(.trouble(.channelRefused))

        await #expect(throws: SessionLaunchError.sessionsRefused) {
            try await asker.run(line: "attach")
        }

        #expect(record(of: machine, in: store) == ConnectionRecord(number: 1, phase: .open, notRun: .channelRefused))
        #expect(machine.standing == .connected)

        let program = try await asker.run(line: "attach")

        #expect(record(of: machine, in: store) == ConnectionRecord(number: 1, phase: .open))

        // Not run again, and then the link goes and another opens.
        link.willRun(.trouble(.commandRefused))
        _ = try? await asker.run(line: "attach")

        #expect(record(of: machine, in: store)?.notRun == .commandRefused)

        link.tell(.ended(.machineClosed))

        #expect(await eventually { machine.standing == .troubled(Trouble(.connectionLost)) })
        #expect(record(of: machine, in: store)?.notRun == .commandRefused)

        bench.ssh.willAnswer(.loggedIn)

        #expect(await asker.whenOpen() == nil)
        #expect(record(of: machine, in: store) == ConnectionRecord(number: 1, phase: .open))

        _ = program
    }

    // MARK: Two machines at one place

    /// Two machines at one place: the second's try is under way without a host key
    /// when the person trusts the key through the first. That try then fails for
    /// want of the key, and the store has it made again with the key. Whoever waited
    /// for the connection meanwhile waits for the new try, and is not told that the
    /// machine waits for the person.
    @Test func whoWaitedForAMachineWhoseHostKeyWasTrustedMeanwhileIsConnected() async throws {
        let key = SSHHostKey.fresh()
        let store = await bench.store()
        let firstID = try #require(store.add(.sample()))
        let first = try #require(store.machine(firstID))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.unknownHostKey(key)))

        #expect(await eventually { first.hostKeyQuestion != nil })

        let secondID = try #require(store.add(.sample("Workshop as root", user: "root")))
        let second = try #require(store.machine(secondID))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.last?.hostKey == nil)

        let asker = try #require(store.connections.asker(for: second.id))
        let waiting = Task { await asker.whenOpen() }

        try await Task.sleep(for: .milliseconds(20))

        // Trusted through the first machine, whose own try comes behind the second's.
        store.trust(try #require(first.hostKeyQuestion))

        #expect(await eventually { bench.ssh.held == 2 })

        bench.ssh.answer(.trouble(.unknownHostKey(key)))

        #expect(await eventually { bench.ssh.asked.count == 4 && bench.ssh.held == 2 })
        #expect(bench.ssh.asked.last == SSHServer(host: "workshop.example", port: 22, user: "root", hostKey: key))
        #expect(second.standing == .connecting(.reaching))

        bench.ssh.answerNewest(.loggedIn)

        #expect(await waiting.value == nil)
        #expect(second.standing == .connected)
        #expect(second.hostKeyQuestion == nil)
    }

    // MARK: The record changes

    @Test func aMachineThatIsReachedElsewhereGetsAnotherConnectionAndItsLinkIsClosed() async throws {
        let (store, machine, link) = try await connected()
        let old = try #require(store.connections.asker(for: machine.id))

        #expect(await old.whenOpen() == nil)

        // Another name is the same connection.
        #expect(store.change(machine.id, to: .sample("Cellar")))
        #expect(record(of: machine, in: store) == ConnectionRecord(number: 1, phase: .open))
        #expect(!link.isClosed)

        // Another host is another one.
        #expect(store.change(machine.id, to: .sample("Cellar", host: "cellar.example")))
        #expect(link.isClosed)
        #expect(record(of: machine, in: store)?.number == 2)
        #expect(machine.standing == .connecting(.reaching))
        #expect(machine.connectionShown.number == 2)
        #expect(await old.whenOpen() == .hostNotReached(reason: "connectionOver"))
        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.last?.host == "cellar.example")
    }

    @Test func aMachineThatIsRemovedHasItsLinkClosed() async throws {
        let (store, machine, link) = try await connected()

        store.remove(machine.id)

        #expect(link.isClosed)
        #expect(store.state.connections.records.isEmpty)
        #expect(store.connections.asker(for: machine.id) == nil)
        #expect(machine.standing == .connected)
    }

    /// Another key of this phone's: what was made with the one before is ended, and
    /// the machine is asked with the new one.
    @Test func aNewKeyEndsTheLinksMadeWithTheOldOne() async throws {
        let (store, machine, link) = try await connected()

        store.makeNewPhoneKey()

        #expect(link.isClosed)
        #expect(machine.standing == .connecting(.reaching))

        await store.whenTheKeychainIsQuiet()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(record(of: machine, in: store) == ConnectionRecord(number: 2, phase: .trying))
        #expect(bench.ssh.keys.count == 2 && bench.ssh.keys[0] != bench.ssh.keys[1])
    }

    @Test func aStoreThatGoesClosesItsLinks() async throws {
        // Nothing holds the store once its link is handed out of here.
        let link = try await { () async throws -> FakeSSHLink in
            try await connected().link
        }()

        #expect(await eventually { link.isClosed })
    }

    // MARK: The test app

    /// The harmless command of the test app asks as whoever follows a machine's
    /// agent will: for the connection, for a program on it, and how that ended.
    @Test func theTestAppsHarmlessCommandRunsOnTheMachinesConnection() async throws {
        let (store, machine, link) = try await connected()
        let running = Task { await store.harmlessCommand(on: machine.id) }

        #expect(await eventually { link.programs.count == 1 })

        let program = try #require(link.programs.first)

        #expect(link.ran.map(\.line) == ["cat"])
        #expect(await eventually { program.sent == Array("zutto\n".utf8) })

        program.output(Array("zutto\n".utf8))
        program.end(.exited(0))

        let outcome = await running.value

        #expect(outcome == .ran(echoed: true, ending: "status 0"))
        #expect(outcome.words == "cat sent the line back and ended: status 0")
        #expect(bench.ssh.asked.count == 1)

        // Away, it is told so, and nothing is made.
        store.enteredBackground()

        #expect(await store.harmlessCommand(on: machine.id) == .notOpen("away"))
        #expect(await store.harmlessCommand(on: Bench.machineID(9)) == .notOpen("no connection"))
        #expect(machine.connectionShown == ConnectionShown(number: 1, phase: "idle", isThere: false))
    }
}
