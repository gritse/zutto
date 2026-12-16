//
//  ClaudeTrackingTests.swift
//  ZuttoTests
//

import Darwin
import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The agent asks Claude Code which session runs in a session, with a `claude` that
/// is a script the test writes: it answers `agents --json` from a file, and says
/// its process. The program in front of the session is the test's answer.
@Suite(.serialized)
@MainActor
struct ClaudeTrackingTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    private static let first = "5d6e7f80-1111-4222-8333-944455556666"
    private static let second = "6e7f8091-1111-4222-8333-944455556666"

    private static func tracking(of keeper: CatalogKeeper) throws -> ClaudeTracking {
        try #require(keeper.reports.tracking as? ClaudeTracking)
    }

    /// A `claude` in a folder of its own that prints the answer the test wrote, or
    /// sleeps first.
    private static func fakeClaude(in folder: TemporaryFolder, sleeping: Int = 0) throws -> String {
        let path = folder.url.path + "/claude"
        let script = """
            #!/bin/sh
            echo $$ > '\(folder.url.path)/pid'
            sleep \(sleeping) &
            echo $! > '\(folder.url.path)/child'
            wait
            cat '\(folder.url.path)/answer'

            """

        try script.write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        return path
    }

    private static func answer(_ id: String, name: String, in folder: TemporaryFolder) throws {
        let json = #"[{"pid":999,"sessionId":"other"},{"pid":4242,"sessionId":"\#(id)","name":"\#(name)","kind":"interactive"}]"#

        try json.write(toFile: folder.url.path + "/answer", atomically: true, encoding: .utf8)
    }

    /// The session Claude Code lists for the program in front is written into the
    /// catalog, and the one after a `/clear` in its place.
    @Test func sessionThatClaudeCodeListsIsWrittenAndFollowed() async throws {
        let folder = try TemporaryFolder()
        let claude = try Self.fakeClaude(in: folder)
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        let socket = try #require(daemon.kept.session(session)?.socket)
        let keeper = daemon.catalog.keeper

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 1, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: "/tmp", executable: claude, pid: 4242, atPrompt: false) }
        try Self.tracking(of: keeper).delay = .milliseconds(50)

        try Self.answer(Self.first, name: "fix the build", in: folder)
        keeper.heard(.status([CatalogProgramStatus(id: "", state: "working", app: "claude-code")]), on: socket)

        await waitUntil(timeout: .seconds(10)) { daemon.kept.session(session)?.claude != nil }

        #expect(daemon.kept.session(session)?.claude == CatalogClaude(id: Self.first, name: "fix the build"))
        #expect(try CatalogFile(place: daemon.place).read().session(session)?.claude?.id == Self.first)

        // `/clear` reports idle again, as it was.
        keeper.heard(.status([CatalogProgramStatus(id: "", state: "idle", app: "claude-code")]), on: socket)

        await waitUntil(timeout: .seconds(10)) { keeper.reports.lookups.isIdle }

        try Self.answer(Self.second, name: "fix the build", in: folder)
        keeper.heard(.status([CatalogProgramStatus(id: "", state: "idle", app: "claude-code")]), on: socket)

        await waitUntil(timeout: .seconds(10)) { daemon.kept.session(session)?.claude?.id == Self.second }

        #expect(daemon.kept.session(session)?.claude?.id == Self.second)

        await waitUntil(timeout: .seconds(10)) { keeper.reports.lookups.isIdle }

        await daemon.end()
    }

    /// A program in front that is not Claude Code is not asked.
    @Test func otherProgramIsNotAsked() async throws {
        let folder = try TemporaryFolder()
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        let socket = try #require(daemon.kept.session(session)?.socket)
        let keeper = daemon.catalog.keeper
        let asked = Flag()

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 1, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: "/tmp", executable: folder.url.path + "/pi", pid: 4242, atPrompt: false) }
        try Self.tracking(of: keeper).delay = .milliseconds(10)
        try Self.tracking(of: keeper).list = { _, _ in
            asked.raise()

            return nil
        }

        keeper.heard(.status([CatalogProgramStatus(id: "", state: "working", app: "pi")]), on: socket)

        await waitUntil { keeper.reports.lookups.isIdle }

        #expect(!asked.isRaised)
        #expect(daemon.kept.session(session)?.claude == nil)

        await daemon.end()
    }

    /// A `claude` that does not answer in time is given up, and killed with what it
    /// started: nothing of it is left.
    @Test func claudeThatDoesNotAnswerInTimeIsKilled() async throws {
        let folder = try TemporaryFolder()
        let claude = try Self.fakeClaude(in: folder, sleeping: 30)

        try Self.answer(Self.first, name: "slow", in: folder)

        let start = ContinuousClock.now
        let listed = await ClaudeTracking.listed(by: claude, process: 4242, within: .milliseconds(500))

        #expect(listed == nil)
        #expect(ContinuousClock.now - start < .seconds(5))

        try await Self.expectGone(in: folder)
    }

    /// The script and what it started.
    private static func expectGone(in folder: TemporaryFolder) async throws {
        for name in ["pid", "child"] {
            let pid = try #require(pid_t(String(contentsOfFile: folder.url.path + "/" + name, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))

            await waitUntil { kill(pid, 0) != 0 }

            #expect(kill(pid, 0) != 0, "\(name) \(pid) is left")
        }
    }

    /// A look under way when the keeper closes is dropped, and what it ran is ended.
    @Test func lookUnderWayIsEndedWhenTheKeeperCloses() async throws {
        let folder = try TemporaryFolder()
        let claude = try Self.fakeClaude(in: folder, sleeping: 30)
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        let socket = try #require(daemon.kept.session(session)?.socket)
        let keeper = daemon.catalog.keeper

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 1, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: "/tmp", executable: claude, pid: 4242, atPrompt: false) }
        try Self.tracking(of: keeper).delay = .milliseconds(10)
        try Self.answer(Self.first, name: "slow", in: folder)

        keeper.heard(.status([CatalogProgramStatus(id: "", state: "working", app: "claude-code")]), on: socket)

        await waitUntil { FileManager.default.fileExists(atPath: folder.url.path + "/child") }

        keeper.close()

        try await Self.expectGone(in: folder)

        await daemon.end()
    }

    /// A `claude` that answers is read.
    @Test func claudeThatAnswersIsRead() async throws {
        let folder = try TemporaryFolder()
        let claude = try Self.fakeClaude(in: folder)

        try Self.answer(Self.first, name: "fix the build", in: folder)

        let listed = await ClaudeTracking.listed(by: claude, process: 4242, within: .seconds(5))

        #expect(listed == ClaudeCodeProgram.Listed(pid: 4242, sessionId: Self.first, name: "fix the build"))
    }
}
