//
//  ToolAgentHandOverTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An update on a Linux machine: the person installs a newer `zutto-session` while the
/// agent of the older runs, and the next `connect`, which is the newer program, has
/// a daemon of its own take the catalog over, whose holders run on; a `connect` of an
/// older one starts nothing. Two files of the program built with one number stand
/// for the two: the one changed later comes after the other (`AgentOrder`); also
/// one put by `install` in place of the file the agent runs, as a person updates.
@Suite(.enabled(if: Platform.toolIsTheAgent))
@MainActor
struct ToolAgentHandOverTests {
    /// The program's file in the agent's home, made an hour older, and a second copy
    /// of it, made now: the newer.
    private static func newer(_ agent: ToolAgentPlace) throws -> String {
        let newer = agent.home.url.path + "/newer/" + SessionProgram.toolName

        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: agent.tool)
        try FileManager.default.createDirectory(atPath: agent.home.url.path + "/newer", withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: agent.tool, toPath: newer)
        try FileManager.default.setAttributes([.modificationDate: Date(), .posixPermissions: 0o755], ofItemAtPath: newer)

        return newer
    }

    @Test func connectOfANewerProgramHasItsAgentTakeTheCatalogOver() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox, fromACopy: true)
            let newer = try Self.newer(agent)
            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let older = try #require(await agent.reply(on: run, to: nil))
            let first = try #require(older.pid)
            let workspace = UUID().uuidString
            let session = UUID().uuidString

            agent.note(first)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 2, CatalogWorkspace(id: workspace, number: 1))))
            #expect(await agent.reply(on: run, to: 2)?.status == SessionExitStatus.done)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 3, session: session, in: workspace)))
            #expect(await agent.reply(on: run, to: 3)?.status == SessionExitStatus.done)
            run.transport.send(DaemonLine.encoded(CatalogRequest.subscribe(id: 4, since: 0)))
            #expect(await agent.reply(on: run, to: 4)?.status == SessionExitStatus.done)

            let holder = try #require(agent.holders().first)

            agent.note(holder.pid)

            // The newer program's `connect`.
            let again = try agent.connect(through: newer)

            again.transport.send(LinkRun.hello)

            let hello = try #require(await agent.reply(on: again, to: nil))
            let second = try #require(hello.pid)

            agent.note(second)
            #expect(second != first)
            #expect(SystemByHand.executablePath(of: second) == newer)
            #expect((hello.installed ?? 0) > (older.installed ?? 0))

            // The older told its subscriber, and left.
            @MainActor
            func toldRetiring() -> Bool {
                run.lines.contains { DaemonLine.decoded(CatalogEvent.self, from: $0)?.event == CatalogEvent.retiringWord }
            }

            await waitUntil(timeout: .seconds(20)) { toldRetiring() }
            #expect(toldRetiring())
            await waitUntil(timeout: .seconds(20)) { !sandbox.isAlive(first) }
            #expect(!sandbox.isAlive(first))

            again.transport.send(DaemonLine.encoded(CatalogRequest.list(id: 2)))

            let listed = await agent.reply(on: again, to: 2)

            #expect(listed?.sessions?.first { $0.id == session }?.state == .running)
            #expect(agent.holders() == [holder])

            // The older program's `connect` now starts nothing: the newer keeps it.
            let pid = await agent.helloThroughConnect()

            #expect(pid == second)

            run.transport.close()
            _ = await run.ended()
            again.transport.close()
            _ = await again.ended()
        }
    }

    /// The update as a person makes it: `install` puts the program in place of the
    /// file the agent runs, which the system keeps for that agent as deleted, and
    /// the next `connect`, from the same path, has a daemon of its own take the
    /// catalog over, whose holder runs on. One build number for both: the file
    /// installed later is the newer.
    @Test func connectOfTheProgramInstalledOverTheRunningOneTakesTheCatalogOver() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox, fromACopy: true)
            let install = try #require(["/usr/bin/install", "/bin/install"].first { FileManager.default.isExecutableFile(atPath: $0) })
            let staged = agent.home.url.path + "/staged"

            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: agent.tool)

            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let older = try #require(await agent.reply(on: run, to: nil))
            let first = try #require(older.pid)
            let workspace = UUID().uuidString
            let session = UUID().uuidString

            agent.note(first)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 2, CatalogWorkspace(id: workspace, number: 1))))
            #expect(await agent.reply(on: run, to: 2)?.status == SessionExitStatus.done)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 3, session: session, in: workspace)))
            #expect(await agent.reply(on: run, to: 3)?.status == SessionExitStatus.done)

            let holder = try #require(agent.holders().first)

            agent.note(holder.pid)

            // The update: the running file is replaced, not written into.
            try FileManager.default.copyItem(atPath: sandbox.tool, toPath: staged)

            let installed = try await ToolRun.result(of: install, arguments: ["-m", "755", staged, agent.tool])

            #expect(installed.status == EXIT_SUCCESS)
            #expect(Platform.programIsGone(of: first))

            let again = try agent.connect()

            again.transport.send(LinkRun.hello)

            let hello = try #require(await agent.reply(on: again, to: nil))
            let second = try #require(hello.pid)

            agent.note(second)
            #expect(second != first)
            #expect(SystemByHand.executablePath(of: second) == agent.tool)
            #expect((hello.installed ?? 0) > (older.installed ?? 0))

            await waitUntil(timeout: .seconds(20)) { !sandbox.isAlive(first) }
            #expect(!sandbox.isAlive(first))

            again.transport.send(DaemonLine.encoded(CatalogRequest.list(id: 2)))

            let listed = await agent.reply(on: again, to: 2)

            #expect(listed?.sessions?.first { $0.id == session }?.state == .running)
            #expect(agent.holders() == [holder])

            run.transport.close()
            _ = await run.ended()
            again.transport.close()
            _ = await again.ended()
        }
    }
}
