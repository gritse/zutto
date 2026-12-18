//
//  CatalogRenewingTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the sessions from before an update: copies of the agent, each a
// program of its own, as the tool on Linux is not.

extension CatalogRenewingTests {
    /// After an update, the session the copy before started is told `outdated`;
    /// asked, the newer copy ends its holder and starts it again with its own
    /// program, on the same socket, and tells it so no more.
    @Test func sessionOfTheCopyBeforeIsStartedAgainUnderTheNewerCopysProgram() async throws {
        let copies = try AgentCopies()
        let older = try copies.program("1")
        let newer = try copies.program("2")

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(older, socket: "d1", agent: 1, in: sandbox)

            let (peer, _) = try await copies.subscriber()
            let session = try await copies.newSession(peer, sandbox)
            let socket = session.holder.socket

            _ = try await copies.startDaemon(newer, socket: "d2", agent: 2, in: sandbox)

            await waitUntil(timeout: .seconds(30)) { peer.hasEnded }

            let (again, _) = try await copies.subscriber()

            await waitUntil(timeout: .seconds(30)) { again.events.contains { $0.facts?[session.id]?.outdated == true } }

            #expect(again.events.contains { $0.facts?[session.id]?.outdated == true })
            #expect(await again.ask(.restartOutdated(id: 5))?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(60)) {
                again.events.contains { $0.event == CatalogEvent.sessionRestartedWord && $0.session?.id == session.id }
            }

            let ended = again.events.first { $0.event == CatalogEvent.sessionEndedWord && $0.session?.id == session.id }
            let holder = try #require(copies.holders.first { $0.socket == socket })

            sandbox.note(session: holder.pid)

            #expect(ended?.session?.endReason == .renewing)
            #expect(holder.pid != session.holder.pid)
            #expect(!sandbox.isAlive(session.holder.pid))
            #expect(ProgramProcesses.resolved(holder.executable) == ProgramProcesses.resolved(newer))

            await waitUntil(timeout: .seconds(10)) { again.events.last { $0.facts?[session.id] != nil }?.facts?[session.id]?.outdated == nil }

            #expect(again.events.last { $0.facts?[session.id] != nil }?.facts?[session.id]?.outdated == nil)
            #expect(await again.ask(.close(id: 6, session: session.id))?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(30)) { !sandbox.isAlive(holder.pid) }
        }
    }
}
