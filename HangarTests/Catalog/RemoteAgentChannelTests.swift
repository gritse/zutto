//
//  RemoteAgentChannelTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The connection to another Mac's agent and the attaching of its tabs, against a
/// real daemon of the test's, reached through a stable link in `ssh`'s place
/// (`LinkSSH`): `hello`, a snapshot, a session made and attached to by its socket,
/// and how the link's statuses read.
@Suite(.serialized)
@MainActor
struct RemoteAgentChannelTests {
    private static let mac = RemoteMachine.sampleMac()
    private static let tab = WorkspaceTab.ID(workspace: 1, number: 1)

    private func channel(_ ssh: LinkSSH) -> RemoteAgentChannel {
        RemoteAgentChannel(machine: Self.mac, ssh: ssh, connections: FakeRemoteConnections(), commands: SSHCommandLine(for: Self.mac), build: .tests)
    }

    /// The lines a connection got, read in a task as they come.
    private final class Lines {
        var all: [AgentLine] = []

        init(_ lines: AsyncStream<AgentLine>) {
            Task {
                for await line in lines {
                    self.all.append(line)
                }
            }
        }

        var events: [CatalogEvent] {
            all.compactMap { if case .event(let event) = $0 { event } else { nil } }
        }

        func reply(_ id: Int) -> CatalogReply? {
            all.lazy.compactMap { if case .reply(let reply) = $0, reply.id == id { reply } else { nil } }.first
        }
    }

    @Test func theAgentIsGreetedThroughTheLinkAndSubscribedTo() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let link = try LinkRun.link(in: copies.folder, to: program)

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)

            let ssh = LinkSSH(link: link, agentSocket: copies.agentSocket, catalog: copies.catalog.url.path)
            let channel = channel(ssh)
            let lines = Lines(try await channel.connect())

            channel.send(.subscribe(id: 1, since: 0))

            await waitUntil(timeout: .seconds(30)) { lines.reply(1) != nil }

            #expect(lines.reply(1)?.status == SessionExitStatus.done)
            #expect(lines.events.first?.event == CatalogEvent.snapshotWord)
            #expect(ssh.calls == [.bridge(SSHCommandLine(for: Self.mac).connectAgent(of: .tests))])

            // The app closes its end: the link ends with 0, which says nothing.
            channel.disconnect()

            await waitUntil(timeout: .seconds(30)) { lines.all.last == .ended(.connectionEnded) }

            #expect(lines.all.last == .ended(.connectionEnded))
        }
    }

    /// A tab of the Mac attaches to its holder by the socket the catalog has, through
    /// the link's `attach`.
    @Test func aSessionMadeThroughTheLinkIsAttachedToByItsSocket() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let link = try LinkRun.link(in: copies.folder, to: program)

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)

            let ssh = LinkSSH(link: link, agentSocket: copies.agentSocket, catalog: copies.catalog.url.path)
            let channel = channel(ssh)
            let lines = Lines(try await channel.connect())
            let session = UUID().uuidString

            channel.send(.subscribe(id: 1, since: 0))
            channel.send(.create(id: 2, AgentCopies.workspace))
            channel.send(.create(id: 3, session: session, in: AgentCopies.workspace.id))

            await waitUntil(timeout: .seconds(30)) { lines.reply(3) != nil }

            #expect(lines.reply(3)?.status == SessionExitStatus.done)

            let added = lines.events.first { $0.event == CatalogEvent.sessionAddedWord }
            let socket = try #require(added?.session?.socket)

            sandbox.sockets.append(socket)

            let launcher = RemoteSessionLauncher(ssh: ssh, connections: FakeRemoteConnections(), build: .tests)
            let attached = launcher.attach(socket, for: Self.tab, on: Self.mac)

            await waitUntil(timeout: .seconds(30)) { (attached.processes?.shell ?? 0) > 0 || attached.loss != nil }

            let shell = try #require(attached.processes?.shell)

            sandbox.note(shell: shell, running: "cat")

            #expect(attached.loss == nil)
            #expect(ssh.calls.last == .bridge(SSHCommandLine(for: Self.mac).attach(socket, of: .tests)))

            attached.close()
            channel.disconnect()
        }
    }

    /// A socket the catalog has not told yet is no session to attach to.
    @Test func aSocketNotKnownIsLostAsUnreachable() async {
        let ssh = LinkSSH(link: "/nonexistent", agentSocket: "", catalog: "")
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: FakeRemoteConnections(), build: .tests)
        let attached = launcher.attach(nil, for: Self.tab, on: Self.mac)

        await waitUntil(timeout: .seconds(30)) { attached.loss != nil }

        #expect(attached.loss == .unreachable)
        #expect(ssh.calls.isEmpty)
    }

    /// The link's statuses say why a Mac was not reached, as the header words it.
    @Test(arguments: [
        (Int32(127), CatalogTrouble.notInstalled),
        (126, .notInstalled),
        (69, .agentNotRunning),
        (75, .handingOver),
        (76, .handingOver),
        (255, .notReached("ssh: connect to host work-mac port 22: Connection refused")),
        (77, .linkFailed(status: 77, said: "ssh: connect to host work-mac port 22: Connection refused")),
    ])
    func aLinkThatEndsBeforeHelloSaysWhy(status: Int32, trouble: CatalogTrouble) async {
        let ssh = LinkSSH(link: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: status, said: "ssh: connect to host work-mac port 22: Connection refused")

        await #expect(throws: trouble) {
            _ = try await channel(ssh).connect()
        }
    }

    @Test func aMacWhoseSharedConnectionCannotBeMadeIsNotReached() async {
        let connections = FakeRemoteConnections()
        let ssh = LinkSSH(link: "/nonexistent", agentSocket: "", catalog: "")

        connections.failures[Self.mac.id] = .hostNotReached(reason: "Permission denied (publickey)")

        let channel = RemoteAgentChannel(machine: Self.mac, ssh: ssh, connections: connections, commands: SSHCommandLine(for: Self.mac), build: .tests)

        await #expect(throws: CatalogTrouble.notReached("Permission denied (publickey)")) {
            _ = try await channel.connect()
        }

        #expect(ssh.calls.isEmpty)
    }

    @Test func aLinkThatEndsWithZeroSaysNothingOfTheAgent() {
        #expect(RemoteAgentChannel.trouble(of: .exited(0), said: "") == nil)
        #expect(RemoteAgentChannel.trouble(of: .cutShort, said: "") == .notReached(""))
    }
}
