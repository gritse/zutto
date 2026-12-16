//
//  CatalogClaudeImportCreateTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A `create` that carries a Claude Code session (an import): the agent writes its id
/// in lowercase, brings one id over once, and has the new shell typed the line that
/// resumes it, in a directory that is there.
@Suite(.serialized)
@MainActor
struct CatalogClaudeImportCreateTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    private static let outside = "7f8091a2-1111-4222-8333-944455556666"

    /// A daemon with one workspace, whose tracker types `resume <id>`.
    private static func served() async throws -> (ServedCatalog, CatalogPeer) {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        daemon.catalog.keeper.reports.tracking = LostSessionsCatalog.ResumingTracking()
        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))

        return (daemon, peer)
    }

    /// The id is kept in lowercase and its line typed, though the settings say not to
    /// resume: the person asked for it.
    @Test func createWithClaudeWritesItAndTypesItsResumeLine() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served()
        let session = UUID().uuidString

        _ = await peer.ask(.settings(id: 2, CatalogSettings(resumeClaude: false)))

        let claude = CatalogClaude(id: Self.outside.uppercased(), name: "fix the build")
        let reply = await peer.ask(.create(id: 3, session: session, in: Self.workspace, directory: folder.url.path, claude: claude))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(daemon.kept.session(session)?.claude == CatalogClaude(id: Self.outside, name: "fix the build"))
        #expect(daemon.fakeHolding?.shells.map(\.input) == ["resume \(Self.outside)"])

        await daemon.end()
    }

    /// A shell whose directory is gone starts at home, where nothing is typed.
    @Test func directoryThatIsGoneTypesNothing() async throws {
        let (daemon, peer) = try await Self.served()
        let claude = CatalogClaude(id: Self.outside)

        _ = await peer.ask(.create(id: 2, session: UUID().uuidString, in: Self.workspace, directory: "/no/such/folder", claude: claude))

        #expect(daemon.fakeHolding?.shells.map(\.input) == [nil])

        await daemon.end()
    }

    @Test func createWithClaudeThatIsNoUUIDIsRefused() async throws {
        let (daemon, peer) = try await Self.served()
        let reply = await peer.ask(.create(id: 2, session: UUID().uuidString, in: Self.workspace, claude: CatalogClaude(id: "x; rm -rf ~")))

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(daemon.kept.sessions.isEmpty)
        #expect(daemon.fakeHolding?.shells.isEmpty == true)

        await daemon.end()
    }

    /// One Claude Code session is brought over once, whatever the case of its id.
    @Test func secondCreateOfOneClaudeIdDoesNotFit() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served()

        _ = await peer.ask(.create(id: 2, session: UUID().uuidString, in: Self.workspace, directory: folder.url.path, claude: CatalogClaude(id: Self.outside)))

        let again = CatalogClaude(id: Self.outside.uppercased())
        let reply = await peer.ask(.create(id: 3, session: UUID().uuidString, in: Self.workspace, directory: folder.url.path, claude: again))

        #expect(reply?.status == CatalogReply.notApplicableStatus)
        #expect(daemon.kept.sessions.count == 1)

        await daemon.end()
    }

    /// An imported session whose Claude Code never came, its shell at the prompt and
    /// nothing reported, has the id taken away by the look that follows the import.
    @Test func importedSessionWhoseClaudeNeverCameLosesItsID() async throws {
        let folder = try TemporaryFolder()
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString
        let keeper = daemon.catalog.keeper
        let socket = SessionFolder.socket(named: session, in: keeper.socketFolder)

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: folder.url.path, executable: "/bin/zsh", pid: 4321, atPrompt: true) }
        keeper.reports.importLookDelay = .milliseconds(50)

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace, directory: folder.url.path, claude: CatalogClaude(id: Self.outside)))

        await waitUntil { daemon.kept.session(session)?.claude == nil }

        #expect(daemon.kept.session(session)?.claude == nil)

        await waitUntil { keeper.reports.lookups.isIdle }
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
            // The agent's holder is no session the sandbox ends by itself: whatever
            // serves the folder is killed afterwards, also when the test throws.
            let program = URL(fileURLWithPath: SessionSandbox.agentProgram).lastPathComponent

            sandbox.afterwards.append {
                for holder in ProgramProcesses.holders(inside: folder.url.path) ?? [] where SessionSandbox.isRunning(holder.pid, oneOf: [program]) {
                    SystemByHand.kill(holder.pid, SIGKILL)
                }
            }

            let daemon = try ServedCatalog(in: folder, holders: { folder in
                Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder, grace: .zero, shellProgram: shell, log: .none)
            })

            let peer = try await daemon.peer()
            let session = UUID().uuidString

            daemon.catalog.keeper.reports.tracking = LostSessionsCatalog.ResumingTracking()
            sandbox.sockets.append(folder.url.path + "/" + session)

            _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

            let claude = CatalogClaude(id: Self.outside)
            let reply = await peer.ask(.create(id: 2, session: session, in: Self.workspace, directory: scripts.url.path, claude: claude))

            #expect(reply?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(20)) { FileManager.default.fileExists(atPath: typed) }

            // Typed once: nothing more comes after the shell's next prompt.
            try await Task.sleep(for: .seconds(2))

            #expect(try String(contentsOfFile: typed, encoding: .utf8) == "resume \(Self.outside)\n")

            _ = await peer.ask(.close(id: 3, workspace: Self.workspace))

            await waitUntil(timeout: .seconds(20)) { ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true }

            #expect(ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true)

            await daemon.end()
        }
    }
}
