//
//  CatalogHandoverTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// An update hands the catalog over: two copies of the agent, made by the test in a
/// short folder of its own as the app makes them (`Agents/<name>/Hangar Agent.app`),
/// each a real daemon with a catalog and a build number of its own. The newer takes
/// the catalog over, adopts the older one's holders, which keep their processes, and
/// ends them with their sessions; an older or equal one leaves it; the agent inside
/// an app is never a copy, and its sessions are never adopted or ended.
@Suite(.serialized)
@MainActor
struct CatalogHandoverTests {
    private static let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000002", number: 1)

    /// A folder of the test's own with a copy of the agent for each name, and the
    /// sessions' folder, where the daemons' sockets are too.
    @MainActor
    private struct Copies {
        let folder: TemporaryFolder
        let sessions: String
        let catalog: TemporaryFolder

        init() throws {
            folder = try TemporaryFolder.short()
            sessions = folder.url.path + "/s"
            catalog = try TemporaryFolder()

            // A sessions' folder is the user's alone, or nothing listens in it.
            try FileManager.default.createDirectory(atPath: sessions, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }

        /// The program of a new copy of the agent in the app the tests run in.
        func program(_ name: String) throws -> String {
            let bundle = URL(fileURLWithPath: SessionSandbox.agentProgram)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            let copy = folder.url.appending(path: "Agents/" + name)
            let target = copy.appending(path: bundle.lastPathComponent)

            try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: bundle, to: target)

            return DaemonProgram.executable(inBundle: target.path)
        }

        var agentSocket: String {
            sessions + "/" + "agent"
        }

        var holders: [HolderProcess] {
            ProgramProcesses.holders(inside: sessions) ?? []
        }

        func startDaemon(_ program: String, socket: String, agent: Int, in sandbox: SessionSandbox, listens: Bool = true) async throws -> SessionSandbox.StartedDaemon {
            try await sandbox.startDaemon(program: program, catalog: catalog.url.path, socket: sessions + "/" + socket, agent: agent, listens: listens)
        }
    }

    /// A Hangar that said `hello` on the agent's socket and subscribed.
    private static func subscriber(_ copies: Copies, since revision: Int = 0) async throws -> (peer: CatalogPeer, hello: CatalogReply?) {
        let peer = try CatalogPeer(socket: copies.agentSocket)
        let hello = await peer.hello()

        _ = await peer.ask(.subscribe(id: 1, since: revision))

        return (peer, hello)
    }

    /// A session with a window running `cat`, so that its holder does not end by
    /// itself however long the daemons take.
    private static func newSession(_ peer: CatalogPeer, _ copies: Copies, _ sandbox: SessionSandbox) async throws -> (id: String, holder: HolderProcess) {
        let id = UUID().uuidString
        let socket = copies.sessions + "/" + id

        sandbox.sockets.append(socket)

        #expect(await peer.ask(.create(id: 2, Self.workspace))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.create(id: 3, session: id, in: Self.workspace.id))?.status == SessionExitStatus.done)

        let window = SessionClient(transport: try sandbox.transport(to: socket), hello: .current)

        window.resize(to: .sample)
        window.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

        await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

        sandbox.note(shell: try #require(window.processes?.shell), running: "cat")

        return (id, try #require(copies.holders.first { $0.socket == socket }))
    }

    @Test func newerAgentTakesTheCatalogOverAndAdoptsTheOlderOnesHolders() async throws {
        let copies = try Copies()
        let older = try copies.program("1")
        let newer = try copies.program("2")

        try await SessionSandbox.run { sandbox in
            let first = try await copies.startDaemon(older, socket: "d1", agent: 1, in: sandbox)
            let (peer, hello) = try await Self.subscriber(copies)
            let session = try await Self.newSession(peer, copies, sandbox)
            let revision = try #require(peer.events.compactMap(\.revision).max())

            _ = try await copies.startDaemon(newer, socket: "d2", agent: 2, in: sandbox)

            // The older one told its subscribers, and ended with 0.
            await waitUntil(timeout: .seconds(30)) { peer.hasEnded }

            #expect(peer.events.last?.event == CatalogEvent.retiringWord)
            #expect(await first.exitStatus() == EX_OK)
            #expect(!FileManager.default.fileExists(atPath: copies.sessions + "/d1"))

            // The newer one serves the same catalog, from the same revision on, and
            // has the same holder, which it ends with its session.
            let (again, newHello) = try await Self.subscriber(copies, since: revision)

            #expect(newHello?.agent == 2)
            #expect(newHello?.catalogID == hello?.catalogID)
            #expect(again.replies.last?.status == SessionExitStatus.done)
            #expect(copies.holders == [session.holder])
            #expect(sandbox.isAlive(session.holder.pid))
            #expect(await again.ask(.close(id: 4, session: session.id))?.status == SessionExitStatus.done)
            #expect(again.events.last?.event == CatalogEvent.sessionClosedWord)
            #expect(again.events.last?.revision == revision + 1)

            await waitUntil(timeout: .seconds(30)) { !sandbox.isAlive(session.holder.pid) }

            #expect(!sandbox.isAlive(session.holder.pid))
        }
    }

    @Test(arguments: [1, 2])
    func olderOrEqualAgentLeavesTheCatalogAndEndsWithZero(agent: Int) async throws {
        let copies = try Copies()
        let keeping = try copies.program("2")
        let other = try copies.program("1")

        try await SessionSandbox.run { sandbox in
            let first = try await copies.startDaemon(keeping, socket: "d2", agent: 2, in: sandbox)
            let second = try await copies.startDaemon(other, socket: "d1", agent: agent, in: sandbox, listens: false)

            #expect(await second.exitStatus() == EX_OK)
            #expect(!FileManager.default.fileExists(atPath: copies.sessions + "/d1"))

            let (peer, hello) = try await Self.subscriber(copies)

            #expect(hello?.agent == 2)
            #expect(hello?.pid == first.pid)
            #expect(await peer.ask(.ping(id: 5))?.status == SessionExitStatus.done)
        }
    }

    /// A session of the agent inside the app, on a socket the catalog has, is
    /// neither adopted nor ended: not by a look, and not by closing the session.
    @Test func sessionOfTheAgentInsideTheAppIsNeverAdoptedOrEnded() async throws {
        let copies = try Copies()
        let program = try copies.program("1")

        try await SessionSandbox.run { sandbox in
            let daemon = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)
            let (peer, _) = try await Self.subscriber(copies)
            let session = try await Self.newSession(peer, copies, sandbox)
            let socket = session.holder.socket

            SystemByHand.kill(session.holder.pid, SIGKILL)

            await waitUntil(timeout: .seconds(30)) {
                peer.events.contains { $0.event == CatalogEvent.sessionEndedWord && $0.session?.id == session.id }
            }

            unlink(socket)

            let run = try await sandbox.runAgent([DaemonProgram.sessionWord, "start", socket])
            let pid = try #require(pid_t(String(decoding: run.output, as: UTF8.self).trimmingCharacters(in: .newlines)))

            sandbox.note(session: pid)

            let events = peer.events.count

            SystemByHand.kill(daemon.pid, SIGUSR1)
            #expect(await peer.ask(.ping(id: 6))?.status == SessionExitStatus.done)
            #expect(await peer.ask(.close(id: 7, session: session.id))?.status == SessionExitStatus.done)

            SystemByHand.kill(daemon.pid, SIGUSR1)
            #expect(await peer.ask(.ping(id: 8))?.status == SessionExitStatus.done)

            #expect(sandbox.isAlive(pid))
            #expect(!peer.events.dropFirst(events).contains { $0.event == CatalogEvent.sessionRestartedWord })
        }
    }
}
