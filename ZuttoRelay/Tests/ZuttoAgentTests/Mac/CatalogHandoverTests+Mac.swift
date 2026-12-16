//
//  CatalogHandoverTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the hand-over: the agent inside an app is no copy.

extension CatalogHandoverTests {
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

            let run = try await sandbox.runAgent(SessionProgram.agentUnderTest.words + ["start", socket])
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
