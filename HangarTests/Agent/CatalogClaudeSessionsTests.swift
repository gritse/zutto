//
//  CatalogClaudeSessionsTests.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The import of Claude Code sessions through the agent: `claude_sessions` lists, with
/// a `claude` that is a script the test writes, the sessions that run outside the
/// catalog, and a `create` that carries a Claude Code session writes it and types the
/// line that resumes it into the new shell.
@Suite(.serialized)
@MainActor
struct CatalogClaudeSessionsTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    private static let inCatalog = "5d6e7f80-1111-4222-8333-944455556666"
    private static let inHolder = "6e7f8091-1111-4222-8333-944455556666"
    private static let outside = "7f8091a2-1111-4222-8333-944455556666"

    /// A `claude` that prints what the test wrote, or sleeps first, and says its
    /// process and its child's.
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

    /// Four sessions: one the catalog has, one under a holder of the catalog's, one
    /// outside it, and one in the background.
    private static func answer(in folder: TemporaryFolder) throws {
        let json = """
            [{"pid":3001,"sessionId":"\(inCatalog)","cwd":"/a","kind":"interactive"},
            {"pid":2002,"sessionId":"\(inHolder)","cwd":"/b","kind":"interactive"},
            {"pid":4001,"sessionId":"\(outside)","cwd":"/c","kind":"interactive","name":"fix the build","status":"busy","startedAt":1765000000000},
            {"pid":5001,"sessionId":"\(UUID().uuidString)","cwd":"/d","kind":"background"}]
            """

        try json.write(toFile: folder.url.path + "/answer", atomically: true, encoding: .utf8)
    }

    private static func tracking(of daemon: ServedCatalog) throws -> ClaudeTracking {
        try #require(daemon.catalog.keeper.reports.tracking as? ClaudeTracking)
    }

    /// A catalog with two sessions: the first has a Claude Code session, the second
    /// a holder, process 1000.
    private static func served() async throws -> (ServedCatalog, CatalogPeer) {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let first = UUID().uuidString
        let second = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: first, in: workspace))
        _ = await peer.ask(.create(id: 3, session: second, in: workspace))

        var changed = daemon.kept
        let event = changed.set(claude: CatalogClaude(id: inCatalog), session: first)

        #expect(daemon.catalog.keeper.commit(changed, events: [try #require(event)]))

        let socket = try #require(daemon.kept.session(second)?.socket)

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 1000, socket: socket, started: 1, executable: "/t/Hangar Agent")
        daemon.catalog.keeper.reports.parentProcess = { [2002: 2001, 2001: 1000, 1000: 1, 4001: 1, 3001: 1][$0] }

        return (daemon, peer)
    }

    /// Only the session outside the catalog is listed: not the one the catalog has,
    /// not the one in a holder's process tree, not one in the background.
    @Test func listsOnlyTheSessionsOutsideTheCatalog() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served()

        let claude = try Self.fakeClaude(in: folder)

        try Self.tracking(of: daemon).findExecutable = { claude }
        try Self.answer(in: folder)

        let reply = await peer.ask(.claudeSessions(id: 10))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(reply?.claudeSessions == [
            CatalogClaudeSession(id: Self.outside, name: "fix the build", directory: "/c", state: "busy", startedAt: 1_765_000_000_000, pid: 4001),
        ])

        await daemon.end()
    }

    /// No `claude` on this Mac is its own status.
    @Test func noClaudeIsSaid() async throws {
        let (daemon, peer) = try await Self.served()

        try Self.tracking(of: daemon).findExecutable = { nil }

        let reply = await peer.ask(.claudeSessions(id: 10))

        #expect(reply?.status == CatalogReply.claudeNotFoundStatus)
        #expect(reply?.claudeSessions == nil)

        await daemon.end()
    }

    /// A `claude` that does not answer in time is given up, and killed with what it
    /// started.
    @Test func claudeThatDoesNotAnswerInTimeIsKilled() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served()
        let tracking = try Self.tracking(of: daemon)

        let claude = try Self.fakeClaude(in: folder, sleeping: 30)

        tracking.findExecutable = { claude }
        tracking.listingLimit = .milliseconds(500)
        try Self.answer(in: folder)

        let reply = await peer.ask(.claudeSessions(id: 10))

        #expect(reply?.status == CatalogReply.claudeNoAnswerStatus)

        try await Self.expectGone(in: folder)

        await daemon.end()
    }

    /// A listing under way when the keeper closes is ended, with what it ran.
    @Test func listingIsEndedWhenTheKeeperCloses() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served()

        let claude = try Self.fakeClaude(in: folder, sleeping: 30)

        try Self.tracking(of: daemon).findExecutable = { claude }
        try Self.answer(in: folder)

        let asked = Task { await peer.ask(.claudeSessions(id: 10)) }

        await waitUntil { FileManager.default.fileExists(atPath: folder.url.path + "/child") }

        daemon.catalog.keeper.close()

        #expect(await asked.value?.status == CatalogReply.handingOverStatus)

        try await Self.expectGone(in: folder)

        await daemon.end()
    }

    /// The script and what it started.
    private static func expectGone(in folder: TemporaryFolder) async throws {
        for name in ["pid", "child"] {
            let text = try String(contentsOfFile: folder.url.path + "/" + name, encoding: .utf8)
            let pid = try #require(pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)))

            await waitUntil { kill(pid, 0) != 0 }

            #expect(kill(pid, 0) != 0, "\(name) \(pid) is left")
        }
    }

    /// A `create` that imports a Claude Code session writes it into the catalog and
    /// types the line that resumes it, though the settings say not to resume: the
    /// person asked for it.
    @Test func createWithClaudeWritesItAndTypesItsResumeLine() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        daemon.catalog.keeper.reports.tracking = LostSessionsCatalog.ResumingTracking()
        _ = await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))
        _ = await peer.ask(.create(id: 2, CatalogWorkspace(id: Self.workspace, number: 1)))

        let claude = CatalogClaude(id: Self.outside, name: "fix the build")
        let reply = await peer.ask(.create(id: 3, session: session, in: Self.workspace, directory: "/c", claude: claude))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(daemon.kept.session(session)?.claude == claude)
        #expect(daemon.fakeHolding?.shells.map(\.input) == ["resume \(Self.outside)"])

        await daemon.end()
    }

    /// A Claude Code session whose id is no UUID is refused, and nothing is made.
    @Test func createWithClaudeThatIsNoUUIDIsRefused() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

        let reply = await peer.ask(.create(id: 2, session: UUID().uuidString, in: Self.workspace, claude: CatalogClaude(id: "x; rm -rf ~")))

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(daemon.kept.sessions.isEmpty)
        #expect(daemon.fakeHolding?.shells.isEmpty == true)

        await daemon.end()
    }

    /// With a real holder, whose shell writes down each line it reads after its
    /// prompt: the resume line is typed once.
    @Test func realHolderTypesTheResumeLineOnce() async throws {
        let folder = try TemporaryFolder.short()
        let scripts = try TemporaryFolder()
        let shell = scripts.url.path + "/shell"
        let typed = scripts.url.path + "/typed"
        let script = """
            #!/bin/sh
            printf '$ '
            while read line; do
                echo "$line" >> '\(typed)'
                printf '$ '
            done

            """

        try script.write(toFile: shell, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell)

        try await SessionSandbox.run { sandbox in
            let daemon = try ServedCatalog(in: folder, holders: { folder in
                Holders(program: .agentInThisApp, folder: folder, grace: .zero, shellProgram: shell, log: .none)
            })

            let peer = try await daemon.peer()
            let session = UUID().uuidString

            daemon.catalog.keeper.reports.tracking = LostSessionsCatalog.ResumingTracking()
            sandbox.sockets.append(folder.url.path + "/" + session)

            _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

            let reply = await peer.ask(.create(id: 2, session: session, in: Self.workspace, claude: CatalogClaude(id: Self.outside)))

            #expect(reply?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(20)) { FileManager.default.fileExists(atPath: typed) }

            // Typed once: nothing more comes after the shell's next prompt.
            try await Task.sleep(for: .seconds(2))

            #expect(try String(contentsOfFile: typed, encoding: .utf8) == "resume \(Self.outside)\n")

            // The agent's holder is no session the sandbox ends: its close does.
            _ = await peer.ask(.close(id: 3, workspace: Self.workspace))

            await waitUntil(timeout: .seconds(20)) { ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true }

            #expect(ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true)

            await daemon.end()
        }
    }
}
