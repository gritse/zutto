//
//  AgentCopies.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Copies of the agent a test made, as the app makes them (`Agents/<name>/Zutto
/// Agent.app`), in a short folder of its own, with the sessions' folder, where the
/// daemons' sockets are too, and a catalog folder: each daemon a real one with a
/// catalog and a build number of its own. A copy made later was installed later
/// (`AgentOrder`).
@MainActor
struct AgentCopies {
    static let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000002", number: 1)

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

    /// The program of a new copy of the agent under test: of its bundle on a Mac,
    /// of the tool's file on Linux.
    func program(_ name: String) throws -> String {
        let copy = folder.url.appending(path: "Agents/" + name)

        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)

        guard !SystemByHand.agentProgramIsTheTool else {
            let target = copy.appending(path: SessionProgram.toolName)

            try FileManager.default.copyItem(atPath: SessionSandbox.agentProgram, toPath: target.path)

            return target.path
        }

        let bundle = URL(fileURLWithPath: SessionSandbox.agentProgram)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let target = copy.appending(path: bundle.lastPathComponent)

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

    /// A Zutto that said `hello` on the agent's socket and subscribed.
    func subscriber(since revision: Int = 0) async throws -> (peer: CatalogPeer, hello: CatalogReply?) {
        let peer = try CatalogPeer(socket: agentSocket)
        let hello = await peer.hello()

        _ = await peer.ask(.subscribe(id: 1, since: revision))

        return (peer, hello)
    }

    /// A session with a window running `cat`, so that its holder does not end by
    /// itself however long the daemons take.
    func newSession(_ peer: CatalogPeer, _ sandbox: SessionSandbox) async throws -> (id: String, holder: HolderProcess) {
        let id = UUID().uuidString
        let socket = sessions + "/" + id

        sandbox.sockets.append(socket)

        #expect(await peer.ask(.create(id: 2, Self.workspace))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.create(id: 3, session: id, in: Self.workspace.id))?.status == SessionExitStatus.done)

        let window = HolderWindow(transport: try sandbox.transport(to: socket), hello: .current)

        window.resize(to: .sample)
        window.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

        await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

        sandbox.note(shell: try #require(window.processes?.shell), running: "cat")

        // The oldest: a shell being forked looks like its holder for a moment.
        let holder = holders.filter { $0.socket == socket }.min { $0.started < $1.started }

        return (id, try #require(holder))
    }
}
