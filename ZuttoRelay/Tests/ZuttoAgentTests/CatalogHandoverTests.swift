//
//  CatalogHandoverTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An update hands the catalog over between copies of the agent a test made
/// (`AgentCopies`), each a real daemon with a catalog and a build number of its own.
/// The one later in `AgentOrder` (a higher number, or the same one installed later)
/// takes the catalog over, adopts the older one's holders, which keep their
/// processes, and ends them with their sessions; an older one leaves it and ends
/// with 0; of two newer ones at once the newest ends up with it; the agent inside an
/// app is never a copy, and its sessions are never adopted or ended.
@Suite(.serialized)
@MainActor
struct CatalogHandoverTests {
    /// A higher number, or the same number in a copy installed later, as a
    /// rebuild of the agent whose number was not raised.
    @Test(arguments: [(1, 2), (2, 2)])
    func newerAgentTakesTheCatalogOverAndAdoptsTheOlderOnesHolders(olderNumber: Int, newerNumber: Int) async throws {
        let copies = try AgentCopies()
        let older = try copies.program("1")
        let newer = try copies.program("2")

        try await SessionSandbox.run { sandbox in
            let first = try await copies.startDaemon(older, socket: "d1", agent: olderNumber, in: sandbox)
            let (peer, hello) = try await copies.subscriber()
            let session = try await copies.newSession(peer, sandbox)
            let revision = try #require(peer.events.compactMap(\.revision).max())

            _ = try await copies.startDaemon(newer, socket: "d2", agent: newerNumber, in: sandbox)

            // The older one told its subscribers, and ended with 0.
            await waitUntil(timeout: .seconds(30)) { peer.hasEnded }

            #expect(peer.events.last?.event == CatalogEvent.retiringWord)
            #expect(await first.exitStatus() == EX_OK)
            #expect(!FileManager.default.fileExists(atPath: copies.sessions + "/d1"))

            // The newer one serves the same catalog, from the same revision on, and
            // has the same holder, which it ends with its session.
            let (again, newHello) = try await copies.subscriber(since: revision)

            #expect(newHello?.agent == newerNumber)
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

    /// A lower number, or the same number in a copy installed before.
    @Test(arguments: [1, 2])
    func olderAgentLeavesTheCatalogAndEndsWithZero(agent: Int) async throws {
        let copies = try AgentCopies()
        let other = try copies.program("1")
        let keeping = try copies.program("2")

        try await SessionSandbox.run { sandbox in
            let first = try await copies.startDaemon(keeping, socket: "d2", agent: 2, in: sandbox)
            let second = try await copies.startDaemon(other, socket: "d1", agent: agent, in: sandbox, listens: false)

            #expect(await second.exitStatus() == EX_OK)
            #expect(!FileManager.default.fileExists(atPath: copies.sessions + "/d1"))

            let (peer, hello) = try await copies.subscriber()

            #expect(hello?.agent == 2)
            #expect(hello?.pid == first.pid)
            #expect(await peer.ask(.ping(id: 5))?.status == SessionExitStatus.done)
        }
    }

    /// A session of the agent inside the app, on a socket the catalog has, is
    /// neither adopted nor ended: not by a look, and not by closing the session.
    @Test func sessionOfTheAgentInsideTheAppIsNeverAdoptedOrEnded() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")

        try await SessionSandbox.run { sandbox in
            let daemon = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)
            let (peer, _) = try await copies.subscriber()
            let session = try await copies.newSession(peer, sandbox)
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

    /// Two newer agents at once, 2 and 3 against 1: whichever asks first, the
    /// highest ends up with the catalog, and the others end with 0.
    @Test func ofTwoNewerAgentsAtOnceTheNewestKeepsTheCatalog() async throws {
        let copies = try AgentCopies()
        let programs = try ["1", "2", "3"].map(copies.program)

        try await SessionSandbox.run { sandbox in
            let first = try await copies.startDaemon(programs[0], socket: "d1", agent: 1, in: sandbox)

            async let second = copies.startDaemon(programs[1], socket: "d2", agent: 2, in: sandbox, listens: false)
            async let third = copies.startDaemon(programs[2], socket: "d3", agent: 3, in: sandbox, listens: false)

            let others = try await [second, third]

            #expect(await first.exitStatus() == EX_OK)
            #expect(await others[0].exitStatus() == EX_OK)

            await waitUntil(timeout: .seconds(60)) { SocketByHand.isSocket(at: copies.sessions + "/d3") }

            let (_, hello) = try await copies.subscriber()

            #expect(hello?.agent == 3)
            #expect(hello?.pid == others[1].pid)
        }
    }
}
