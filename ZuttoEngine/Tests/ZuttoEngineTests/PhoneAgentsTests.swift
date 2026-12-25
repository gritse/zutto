//
//  PhoneAgentsTests.swift
//  ZuttoEngineTests
//

import CryptoKit
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// The channel to a machine's agent and the owner of the agents' handlers, on a
/// played link: an answer that is no trouble of the machine's is told apart from a
/// machine not reached, word by word, and never reported as one.
@MainActor
struct PhoneAgentsTests {
    private let bench = ConnectionBench()

    private func channel() -> PhoneAgentChannel {
        PhoneAgentChannel(machine: ConnectionBench.machine, system: .linux, asker: bench.asker(), build: .debug, hello: .milliseconds(200))
    }

    /// Why a try to connect failed.
    private func trouble(of channel: PhoneAgentChannel) async -> CatalogTrouble? {
        do {
            _ = try await channel.connect()

            return nil
        } catch {
            return error
        }
    }

    /// Has the engine keep the machine's connection from being made, for this.
    private func standBy(for standBy: StandBy) {
        switch standBy {
        case .away:
            bench.leave()

        case .over:
            bench.connections.execute(.end(connection: 1))

        case .keyAwaited:
            bench.key = .awaited

        case .heldBack:
            bench.connections.execute(.holdBack(connection: 1, until: bench.timing.now + .seconds(60)))
        }
    }

    /// Each word that is no trouble: the shared library's channel says a machine
    /// not reached, in the word, and the engine's remembers that it was only told to
    /// stand by, once.
    @Test(arguments: [StandBy.away, .over, .keyAwaited, .heldBack])
    func aChannelToldToStandByRemembersThatItWasNoTrouble(standBy: StandBy) async throws {
        // Made before the connection is over: whoever still asks belongs to what is over.
        let channel = channel()

        self.standBy(for: standBy)

        #expect(await trouble(of: channel) == .notReached(standBy.rawValue))
        #expect(channel.takeStandBy() == standBy)
        #expect(channel.takeStandBy() == nil)
        #expect(bench.ssh.asked.isEmpty)
    }

    /// The same while the link is there and the program is not run, as the app was
    /// left in between.
    @Test func aProgramThatIsNotRunAsTheAppWasLeftIsNoTroubleEither() async throws {
        let asker = bench.asker()

        await bench.open(asker)
        bench.leave()

        await #expect(throws: SessionLaunchError.away) {
            try await asker.run(line: "connect")
        }

        #expect(asker.stoodBy == .away)
    }

    /// A trouble is a trouble: a machine that was not reached, one that waits for
    /// the person, and a program the machine did not run are remembered as none.
    @Test(arguments: [SSHTrouble.noAnswer, .offline, .tooSlow, .loginRefused, .unknownHostKey(.golden), .cancelled])
    func aTroubleIsNotRememberedAsAStandBy(trouble: SSHTrouble) async throws {
        let channel = channel()

        bench.ssh.willAnswer(.trouble(trouble))

        let failed = await self.trouble(of: channel)

        let reason = SessionLaunchError(trouble).reason

        #expect(failed == (trouble.waitsForThePerson ? CatalogTrouble.needsThePerson(reason) : .notReached(reason)))
        #expect(channel.takeStandBy() == nil)
        #expect(bench.ssh.asked.count == 1)
    }

    /// A channel that was told to stand by and then fails for a trouble forgets the
    /// first: each try says what it came to.
    @Test func whatATryCameToIsNotTheTryBefore() async throws {
        let channel = channel()

        standBy(for: .heldBack)

        #expect(await trouble(of: channel) == .notReached("heldBack"))

        bench.connections.execute(.holdBack(connection: 1, until: nil))
        bench.ssh.willAnswer(.trouble(.noAnswer))

        #expect(await trouble(of: channel) == .notReached("noAnswer"))
        #expect(channel.takeStandBy() == nil)
    }

    // MARK: The owner of the handlers

    /// The owner reports a handler's word that its machine was not reached as what
    /// it was: a stand-by, which is kept from the shared library's part of the
    /// state, or the trouble.
    @Test(arguments: [StandBy.away, .keyAwaited, .heldBack])
    func theOwnerReportsAStandByAsNoTrouble(standBy: StandBy) async throws {
        let agents = PhoneAgents(connections: bench.connections, build: .debug, timing: bench.timing)
        var actions: [MobileAction] = []

        agents.onAction = { actions.append($0) }

        self.standBy(for: standBy)
        agents.execute(.connect(ConnectionBench.machine.catalog)) { _ in .linux }

        await bench.until { !actions.isEmpty }

        #expect(actions == [.stoodBy(ConnectionBench.machine, standBy)])
        #expect(agents.hasChannel(for: ConnectionBench.machine))
        #expect(bench.ssh.asked.isEmpty)

        // The same handler, asked again when the reason is over, tries the machine.
        bench.connections.execute(.there)
        bench.connections.execute(.holdBack(connection: 1, until: nil))
        bench.key = .ready(SSHSigner(p256: P256.Signing.PrivateKey()))
        bench.ssh.willAnswer(.trouble(.noAnswer))
        agents.execute(.connect(ConnectionBench.machine.catalog)) { _ in .linux }

        await bench.until { actions.count == 2 }

        #expect(actions.last == .catalog(.unreachable(ConnectionBench.machine.catalog, .notReached("noAnswer"))))
        #expect(bench.ssh.asked.count == 1)

        agents.stop()

        #expect(!agents.hasChannel(for: ConnectionBench.machine))
    }

    /// A machine that is not listed, or has no connection, gets no channel, and
    /// nothing is connected to.
    @Test func aMachineWithoutAConnectionGetsNoChannel() async throws {
        let agents = PhoneAgents(connections: bench.connections, build: .debug, timing: bench.timing)
        let unknown = Bench.machineID(9)

        agents.execute(.connect(unknown.catalog)) { _ in .linux }
        agents.execute(.connect(ConnectionBench.machine.catalog)) { _ in nil }
        agents.execute(.connect(.thisMac)) { _ in .mac }

        try await Task.sleep(for: .milliseconds(20))

        #expect(!agents.hasChannel(for: unknown))
        #expect(!agents.hasChannel(for: ConnectionBench.machine))
        #expect(bench.ssh.asked.isEmpty)
    }
}

nonisolated extension SessionLaunchError {
    /// The reason whoever asked is told, for a way that failed or waits.
    var reason: String {
        switch self {
        case .hostNotReached(let reason), .needsThePerson(let reason): reason
        default: message
        }
    }
}
