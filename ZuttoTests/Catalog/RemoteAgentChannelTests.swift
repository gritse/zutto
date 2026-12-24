//
//  RemoteAgentChannelTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgentTestSupport
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The connection to another Mac's agent and the attaching of its tabs, against a
/// real daemon of the test's, reached through the agent's link in a home folder of
/// the test's, by the words `ssh` would run there, through a real shell (`LinkSSH`):
/// `hello`, a snapshot, a session made and attached to by its socket, and a Mac
/// without Zutto.
@Suite(.serialized)
@MainActor
struct RemoteAgentChannelTests {
    static let mac = RemoteMachine.sampleMac()
    static let tab = WorkspaceTab.ID(workspace: 1, number: 1)

    static func channel(_ ssh: LinkSSH, connections: FakeRemoteConnections = FakeRemoteConnections()) -> RemoteAgentChannel {
        RemoteAgentChannel(machine: mac, ssh: ssh, connections: connections, commands: SSHCommandLine(for: mac), build: .tests, endLimit: .seconds(20))
    }

    /// The lines a connection got, read in a task as they come.
    final class Lines {
        var all: [AgentLine] = []
        var hasEnded = false

        init(_ lines: AsyncStream<AgentLine>) {
            Task {
                for await line in lines {
                    self.all.append(line)
                }

                self.hasEnded = true
            }
        }

        var events: [CatalogEvent] {
            all.compactMap { if case .event(let event) = $0 { event } else { nil } }
        }

        func reply(_ id: Int) -> CatalogReply? {
            all.lazy.compactMap { if case .reply(let reply) = $0, reply.id == id { reply } else { nil } }.first
        }
    }

    /// A daemon of the test's, and `ssh` to a Mac whose home has the link to it.
    private static func mac(in sandbox: SessionSandbox) async throws -> (copies: AgentCopies, ssh: LinkSSH, home: TemporaryFolder) {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let home = try TemporaryFolder()

        try LinkSSH.link(inHome: home.url.path, to: program)
        _ = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)

        return (copies, LinkSSH(home: home.url.path, agentSocket: copies.agentSocket, catalog: copies.catalog.url.path), home)
    }

    @Test func theAgentIsGreetedThroughTheLinkAndSubscribedTo() async throws {
        try await SessionSandbox.run { sandbox in
            let made = try await Self.mac(in: sandbox)
            let channel = Self.channel(made.ssh)
            let lines = Lines(try await channel.connect().lines)

            channel.send(.subscribe(id: 1, since: 0))

            await waitUntil(timeout: .seconds(30)) { lines.reply(1) != nil }

            #expect(lines.reply(1)?.status == SessionExitStatus.done)
            #expect(lines.events.first?.event == CatalogEvent.snapshotWord)
            #expect(made.ssh.calls == [.bridge(SSHCommandLine(for: Self.mac).connectAgent(of: .tests))])

            // The app closes its end: the link ends with 0, which says nothing, and
            // the lines end without a reason.
            channel.disconnect()

            await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

            #expect(!lines.all.contains { if case .ended = $0 { true } else { false } })
        }
    }

    /// A tab of the Mac attaches to its holder by the socket the catalog has, through
    /// the link's `attach`, the socket quoted for the Mac's shell.
    @Test func aSessionMadeThroughTheLinkIsAttachedToByItsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let made = try await Self.mac(in: sandbox)
            let channel = Self.channel(made.ssh)
            let lines = Lines(try await channel.connect().lines)
            let session = UUID().uuidString

            channel.send(.subscribe(id: 1, since: 0))
            channel.send(.create(id: 2, AgentCopies.workspace))
            channel.send(.create(id: 3, session: session, in: AgentCopies.workspace.id))

            await waitUntil(timeout: .seconds(30)) { lines.reply(3) != nil }

            #expect(lines.reply(3)?.status == SessionExitStatus.done)

            let added = lines.events.first { $0.event == CatalogEvent.sessionAddedWord }
            let socket = try #require(added?.session?.socket)

            sandbox.sockets.append(socket)

            let launcher = RemoteSessionLauncher(ssh: made.ssh, connections: FakeRemoteConnections(), build: .tests)
            let attached = launcher.attach(socket, for: Self.tab, on: Self.mac, saying: .thisZuttoKeepingOthers)

            await waitUntil(timeout: .seconds(30)) { (attached.processes?.shell ?? 0) > 0 || attached.loss != nil }

            let shell = try #require(attached.processes?.shell)

            sandbox.note(shell: shell, running: "cat")

            #expect(attached.loss == nil)
            #expect(made.ssh.calls.last == .bridge(SSHCommandLine(for: Self.mac).attach(socket, of: .tests)))

            attached.close()
            channel.disconnect()
        }
    }

    /// A home without the link: the Mac's shell finds no program (127).
    @Test func aMacWithoutTheLinkHasNoZuttoInstalled() async throws {
        let home = try TemporaryFolder()
        let ssh = LinkSSH(home: home.url.path, agentSocket: "", catalog: "")

        await #expect(throws: CatalogTrouble.notInstalled) {
            _ = try await Self.channel(ssh).connect()
        }
    }

    /// A Mac tab whose link is missing says so as of a Mac, not of `zutto-session`.
    @Test func aMacTabWithoutTheLinkSaysZuttoWasNotFoundOnTheMac() async throws {
        let home = try TemporaryFolder()
        let ssh = LinkSSH(home: home.url.path, agentSocket: "", catalog: "")
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: FakeRemoteConnections(), build: .tests)
        let attached = launcher.attach("/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91", for: Self.tab, on: Self.mac, saying: .thisZuttoKeepingOthers)

        await waitUntil(timeout: .seconds(30)) { attached.loss != nil }

        #expect(attached.loss == .couldNotReach(.agentMissing(.mac)))
    }

    /// A socket the catalog has not told yet is no session to attach to.
    @Test func aSocketNotKnownIsLostAsUnreachable() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: FakeRemoteConnections(), build: .tests)
        let attached = launcher.attach(nil, for: Self.tab, on: Self.mac, saying: .thisZuttoKeepingOthers)

        await waitUntil(timeout: .seconds(30)) { attached.loss != nil }

        #expect(attached.loss == .unreachable)
        #expect(ssh.calls.isEmpty)
    }
}
