//
//  AgentLinkConnectTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `connect` through the stable link, as Zutto on another Mac runs it through `ssh`:
/// it carries the agent's lines both ways; when the agent hands the catalog over it
/// ends with 76, and the next `connect` reaches the new keeper; while the lock is held
/// and nobody listens it waits.
@Suite(.serialized)
@MainActor
struct AgentLinkConnectTests {
    private func connect(_ link: String, _ copies: AgentCopies) throws -> LinkRun {
        try LinkRun(link, [DaemonProgram.connectWord, DaemonProgram.socketOption, copies.agentSocket, DaemonProgram.catalogOption, copies.catalog.url.path])
    }

    private func reply(_ run: LinkRun) async -> CatalogReply? {
        await run.waitForLines(1)

        return run.lines.first.flatMap { DaemonLine.decoded(CatalogReply.self, from: $0) }
    }

    @Test func helloThroughTheLinkIsAnsweredAndTheEndOfInputEndsWithZero() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let link = try LinkRun.link(in: copies.folder, to: program)

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)

            let run = try connect(link, copies)

            run.transport.send(LinkRun.hello)

            #expect(await reply(run)?.agent == 1)

            run.transport.close()

            #expect(await run.ended() == .exited(EXIT_SUCCESS))
        }
    }

    /// `echo hello | connect`: the input is at its end before the reply comes, and the
    /// reply comes all the same.
    @Test func helloWhoseInputIsClosedAtOnceIsAnsweredAllTheSame() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let link = try LinkRun.link(in: copies.folder, to: program)

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(program, socket: "d1", agent: 1, in: sandbox)

            let arguments = [DaemonProgram.connectWord, DaemonProgram.socketOption, copies.agentSocket, DaemonProgram.catalogOption, copies.catalog.url.path]
            let run = try await LinkRun.piped(link, arguments, input: LinkRun.hello)
            let line = run.output.split(separator: 0x0A).first.map(Array.init) ?? []

            #expect(run.status == EXIT_SUCCESS, "connect said: \(run.errors)")
            #expect(DaemonLine.decoded(CatalogReply.self, from: line)?.agent == 1)
        }
    }

    /// The agent hands over while connected: 76; connecting again reaches the newer one.
    @Test func handOverEndsTheConnectionWith76AndTheNextReachesTheNewKeeper() async throws {
        let copies = try AgentCopies()
        let older = try copies.program("1")
        let newer = try copies.program("2")
        let link = try LinkRun.link(in: copies.folder, to: older)

        try await SessionSandbox.run { sandbox in
            _ = try await copies.startDaemon(older, socket: "d1", agent: 1, in: sandbox)

            let first = try connect(link, copies)

            first.transport.send(LinkRun.hello)

            #expect(await reply(first)?.agent == 1)

            _ = try await copies.startDaemon(newer, socket: "d2", agent: 2, in: sandbox)

            #expect(await first.ended() == .exited(AgentBridge.endedByTheAgent))

            let second = try connect(link, copies)

            second.transport.send(LinkRun.hello)

            #expect(await reply(second)?.agent == 2)

            second.transport.close()

            #expect(await second.ended() == .exited(EXIT_SUCCESS))
        }
    }

    /// The lock is held and nobody listens, as in a hand-over: `connect` waits, with
    /// the `hello` in its pipe, and passes it on to whoever listens then.
    @Test func connectWaitsWhileTheLockIsHeldAndReachesWhoeverListensThen() async throws {
        let copies = try AgentCopies()
        let link = try LinkRun.link(in: copies.folder, to: SessionSandbox.agentProgram)
        let lock = open(copies.catalog.url.path + "/lock", O_RDWR | O_CREAT | O_CLOEXEC, 0o600)

        defer {
            close(lock)
        }

        try #require(flock(lock, LOCK_EX | LOCK_NB) == 0)

        let run = try connect(link, copies)

        run.transport.send(LinkRun.hello)

        let listener = try SessionListener(path: copies.agentSocket)

        defer {
            listener.close()
        }

        var accepted: [Int32] = []

        for await _ in listener.readable {
            accepted = listener.acceptWaiting()

            if !accepted.isEmpty {
                break
            }
        }

        let connection = try #require(accepted.first)
        let agent = try #require(DescriptorTransport(socket: connection))
        var heard: [UInt8] = []

        for await bytes in agent.received {
            heard += bytes

            if heard.last == 0x0A {
                break
            }
        }

        #expect(heard == LinkRun.hello)

        agent.send(Array("{\"status\":0}\n".utf8))
        await run.waitForLines(1)
        agent.close()

        #expect(run.lines == [Array("{\"status\":0}".utf8)])
        #expect(await run.ended() == .exited(AgentBridge.endedByTheAgent))
    }
}
