//
//  MachineConnectionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a doubt means on an app's way to a machine (`MachineConnection.doubt`), with
/// a tab and the machine's agent riding one connection that a test plays
/// (`FakeMachineConnection`): it ends nothing, the next to need the connection has it
/// proven, one that answers is kept with every program on it, and only one that does
/// not is replaced. What follows the machine's agent doubts a connection that may
/// well be good, so a way that ended it at a doubt would take every terminal of the
/// machine down with each false alarm.
@MainActor
struct MachineConnectionTests {
    private static let socket = "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
    private static let hello = Array(LinkSSH.agentHello().utf8) + [UInt8(ascii: "\n")]

    /// A machine with a tab attached to a session that said `hello`, and its agent
    /// connected, both on one connection.
    private func ridden() async throws -> (machine: FakeMachineConnection, tab: SessionClient, session: WirePeer, channel: RemoteAgentChannel) {
        let machine = FakeMachineConnection()

        machine.onRun = { program, command in
            if command == .connect(on: .mac, of: .tests) {
                program.peer.send(Self.hello)
            }
        }

        let tab = SessionClient.attached(to: Self.socket, named: "a test's session", on: .mac, through: machine, of: .tests, zutto: "a test's Zutto", takingBack: false, helloTimeout: .seconds(20))

        await waitUntil { machine.programs.count == 1 }

        let session = WirePeer(try #require(machine.programs.first).peer)

        session.tell(.hello(.sample))

        await waitUntil { tab.state.hasSessionHello }

        let channel = RemoteAgentChannel(name: "Work", kind: .mac, connection: machine, build: .tests, endLimit: .milliseconds(200))

        _ = try await channel.connect()

        return (machine, tab, session, channel)
    }

    /// The agent's connection is given up for a request left unanswered, which puts
    /// the machine's connection in doubt, and is made again: the connection answers,
    /// so it is the same one, and the tab that rides it has lost nothing.
    @Test func aDoubtedConnectionThatAnswersKeepsItsPrograms() async throws {
        let made = try await ridden()

        made.channel.giveUp()

        #expect(made.machine.calls.last == .doubt)
        #expect(made.tab.loss == nil)
        #expect(!made.session.hasEnded)

        _ = try await made.channel.connect()

        #expect(made.machine.made == 1)
        #expect(made.machine.programs.count == 3)
        #expect(made.tab.loss == nil)
        #expect(!made.session.hasEnded)

        // The tab still speaks to its session.
        let before = made.session.frameCount

        made.tab.resize(to: .sample)

        await waitUntil { made.session.frameCount > before }

        #expect(made.session.frameCount > before)

        made.tab.close()
        made.channel.disconnect()
    }

    /// The same doubt on a connection that does not answer when it is proven: it is
    /// replaced, the tab that rode it has lost its connection and not its session,
    /// and the agent is reached over the new one.
    @Test func aDoubtedConnectionThatDoesNotAnswerIsReplacedAndItsProgramsEnd() async throws {
        let made = try await ridden()

        made.machine.answers = false
        made.channel.giveUp()

        #expect(made.tab.loss == nil)

        _ = try await made.channel.connect()

        await waitUntil(timeout: .seconds(20)) { made.tab.loss != nil }

        #expect(made.machine.made == 2)
        #expect(made.tab.loss == .connectionLost)
        #expect(made.tab.loss?.saysTheSessionIsGone == false)
        #expect(made.session.hasEnded)

        made.channel.disconnect()
    }

    /// A doubt that nobody follows with a need for the connection ends nothing,
    /// however long it stands.
    @Test func aDoubtAloneEndsNothing() async throws {
        let made = try await ridden()

        made.machine.answers = false
        made.machine.doubt()
        made.machine.doubt()

        try? await Task.sleep(for: .milliseconds(200))

        #expect(made.machine.made == 1)
        #expect(made.tab.loss == nil)
        #expect(!made.session.hasEnded)

        made.tab.close()
        made.channel.disconnect()
    }
}
