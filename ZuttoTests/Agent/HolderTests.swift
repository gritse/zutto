//
//  HolderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The holders of the catalog's sessions, with a real daemon of the test's own and
/// its real holders, in a folder of the test's own: a holder is started once its
/// session is in the catalog, is its own to the system's privacy, ends with its
/// session, and a holder that ends ends its session, also when a daemon before
/// this one started it. Each holder starts its shell by itself, `cat` here, and no
/// window comes.
@Suite(.serialized)
@MainActor
struct HolderTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// The holders that run in a folder.
    static func holders(in folder: TemporaryFolder) -> [HolderProcess] {
        ProgramProcesses.holders(inside: folder.url.path) ?? []
    }

    /// A Zutto that said `hello` to a daemon's agent socket and subscribed.
    static func subscriber(of daemon: SessionSandbox.StartedDaemon) async throws -> CatalogPeer {
        let peer = try CatalogPeer(socket: AgentSocket.path(besideDaemon: daemon.socket))

        _ = await peer.hello()
        _ = await peer.ask(.subscribe(id: 1, since: 0))

        return peer
    }

    /// A new session in a new workspace, whose holder listens once it is answered.
    static func newSession(_ peer: CatalogPeer, in folder: TemporaryFolder, _ sandbox: SessionSandbox) async throws -> (id: String, socket: String) {
        let id = UUID().uuidString
        let socket = folder.url.path + "/" + id

        sandbox.sockets.append(socket)

        if peer.events.allSatisfy({ $0.event != CatalogEvent.workspaceAddedWord }) {
            _ = await peer.ask(.create(id: 2, CatalogWorkspace(id: workspace, number: 1)))
        }

        #expect(await peer.ask(.create(id: 3, session: id, in: workspace))?.status == SessionExitStatus.done)

        return (id, socket)
    }

    static func told(_ peer: CatalogPeer, _ word: String, _ session: String) -> Bool {
        peer.events.contains { $0.event == word && $0.session?.id == session }
    }

    /// A session of the catalog has its shell from its start, without a window: the
    /// holder runs it in the session's directory, and its end by itself, with no
    /// window to see it, closes the session, as a window closes its tab.
    @Test func holderStartsItsShellAndItsEndClosesTheSession() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        // A shell that prints where it is and ends a moment later, once its holder
        // is watched: the holder, with no window, ends with it.
        let shell = catalog.url.path + "/shell"

        try "#!/bin/sh\nsleep 1\npwd\n".write(toFile: shell, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell)

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d", holderShell: shell)
            let peer = try await Self.subscriber(of: daemon)
            let id = UUID().uuidString

            sandbox.sockets.append(folder.url.path + "/" + id)
            _ = await peer.ask(.create(id: 2, CatalogWorkspace(id: Self.workspace, number: 1)))
            _ = await peer.ask(.create(id: 3, session: id, in: Self.workspace))

            await waitUntil(timeout: .seconds(30)) { Self.told(peer, CatalogEvent.sessionClosedWord, id) }

            #expect(Self.told(peer, CatalogEvent.sessionAddedWord, id))
            #expect(Self.told(peer, CatalogEvent.sessionClosedWord, id))
        }
    }

    /// A holder is its own to the system's privacy, and goes with its session: no
    /// process and no socket are left.
    @Test func sessionCreatedThenClosedLeavesNoHolderAndNoSocket() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")
            let peer = try await Self.subscriber(of: daemon)
            let session = try await Self.newSession(peer, in: folder, sandbox)
            let holder = try #require(Self.holders(in: folder).first { $0.socket == session.socket })

            #expect(SocketByHand.isSocket(at: session.socket))
            #expect(SystemByHand.responsible(of: holder.pid) == holder.pid)
            #expect(await peer.ask(.close(id: 4, session: session.id))?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(30)) {
                Self.holders(in: folder).isEmpty && !FileManager.default.fileExists(atPath: session.socket)
            }

            #expect(Self.holders(in: folder).isEmpty)
            #expect(!FileManager.default.fileExists(atPath: session.socket))
        }
    }

    /// A holder that is killed ends its session for every subscriber; a restart
    /// gives the session a new one.
    @Test func killedHolderEndsItsSessionAndARestartStartsANewOne() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")
            let peer = try await Self.subscriber(of: daemon)
            let session = try await Self.newSession(peer, in: folder, sandbox)
            let holder = try #require(Self.holders(in: folder).first)

            SystemByHand.kill(holder.pid, SIGKILL)

            await waitUntil(timeout: .seconds(30)) { Self.told(peer, CatalogEvent.sessionEndedWord, session.id) }

            #expect(Self.told(peer, CatalogEvent.sessionEndedWord, session.id))
            #expect(await peer.ask(.restart(id: 5, session: session.id))?.status == SessionExitStatus.done)
            #expect(Self.told(peer, CatalogEvent.sessionRestartedWord, session.id))

            let again = try #require(Self.holders(in: folder).first)

            #expect(again.socket == session.socket)
            #expect(again != holder)

            // Its shell stays: the session is closed, and the daemon ends its holder.
            _ = await peer.ask(.close(id: 6, session: session.id))

            await waitUntil(timeout: .seconds(30)) { Self.holders(in: folder).isEmpty }
        }
    }

    /// A daemon killed outright leaves its holders running; the next one adopts
    /// them, and ends them with their sessions.
    @Test func daemonStartedAgainAdoptsTheHoldersAndClosesThemCleanly() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let socket = folder.url.path + "/d"
            let first = try await sandbox.startDaemon(catalog: catalog.url.path, socket: socket)
            let session = try await Self.newSession(try await Self.subscriber(of: first), in: folder, sandbox)
            let holder = try #require(Self.holders(in: folder).first)

            // A window with a shell, so that the holder does not end by itself
            // however long the daemons take.
            let window = SessionClient(transport: try sandbox.transport(to: session.socket), hello: .current)

            window.resize(to: .sample)
            window.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

            sandbox.note(shell: try #require(window.processes?.shell), running: "cat")

            SystemByHand.kill(first.pid, SIGKILL)
            _ = await first.exitStatus()
            unlink(socket)

            #expect(sandbox.isAlive(holder.pid))

            let second = try await sandbox.startDaemon(catalog: catalog.url.path, socket: socket)
            let peer = try await Self.subscriber(of: second)

            #expect(peer.events.first?.sessions?.first { $0.id == session.id }?.state == .running)
            #expect(await peer.ask(.close(id: 4, session: session.id))?.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(30)) {
                !sandbox.isAlive(holder.pid) && !FileManager.default.fileExists(atPath: session.socket)
            }

            #expect(!sandbox.isAlive(holder.pid))
            #expect(!FileManager.default.fileExists(atPath: session.socket))
        }
    }
}
