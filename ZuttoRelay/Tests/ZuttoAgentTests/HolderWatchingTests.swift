//
//  HolderWatchingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The agent as the watcher of its holders (`WireFeature.watch`), with real daemons
/// and holders whose shell is `cat`: what a program in a session reports (OSC 7501,
/// any program's) reaches every subscriber in a `status` event and in a snapshot,
/// with when each state began as the holder took it, also of a daemon started
/// again, which tells the same times, while the session's window stays; a holder
/// that takes no watcher is not dialled.
@Suite(.serialized)
@MainActor
struct HolderWatchingTests {
    /// A window on a session's holder, with a shell that runs.
    private static func window(on socket: String, _ sandbox: SessionSandbox) async throws -> HolderWindow {
        let window = HolderWindow(transport: try sandbox.transport(to: socket), hello: .current)

        window.resize(to: .sample)
        window.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

        await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

        sandbox.note(shell: try #require(window.processes?.shell), running: "cat")

        return window
    }

    /// What `cat` prints back of a line typed into it: the report, and a title.
    private static func report(_ state: String, app: String) -> ArraySlice<UInt8> {
        Array("\u{1B}]7501;state=\(state):app=\(app)\u{07}\u{1B}]0;\(app) at work\u{07}\n".utf8)[...]
    }

    private static func status(of session: String, in peer: CatalogPeer) -> [CatalogProgramStatus]? {
        peer.events.last { $0.event == CatalogEvent.statusWord && $0.statuses?[session] != nil }?.statuses?[session]
    }

    /// Records without their times, which are the holder's clock's.
    private static func untimed(_ records: [CatalogProgramStatus]?) -> [CatalogProgramStatus]? {
        records?.map { CatalogProgramStatus(id: $0.id, state: $0.state, app: $0.app) }
    }

    /// A program's report reaches the subscribers, with the title and with when its
    /// state began, and a Zutto that subscribes later has all of it in its snapshot.
    /// The next state has its own time, and the one before keeps its. The window is
    /// not replaced.
    @Test func reportReachesSubscribersWhileTheWindowStays() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")
            let peer = try await CatalogSessions.subscriber(of: daemon)
            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)
            let window = try await Self.window(on: session.socket, sandbox)

            // Pi, and any program that speaks OSC 7501, as well as Claude Code.
            window.write(Self.report("working", app: "pi"))

            await waitUntil(timeout: .seconds(20)) { Self.status(of: session.id, in: peer) != nil }

            let working = Self.status(of: session.id, in: peer)
            let began = try #require(working?.first?.entered?["working"])

            #expect(Self.untimed(working) == [CatalogProgramStatus(id: "", state: "working", app: "pi")])
            #expect(working?.first?.entered == ["working": began])
            // Milliseconds since 1970, of a year from 2023 to 5138.
            #expect((1_700_000_000_000..<100_000_000_000_000).contains(began))
            #expect(peer.events.contains { $0.titles?[session.id] == "pi at work" })
            #expect(window.loss == nil)

            let later = try await CatalogSessions.subscriber(of: daemon)
            let snapshot = try #require(later.events.first)

            #expect(snapshot.statuses?[session.id] == working)
            #expect(snapshot.titles?[session.id] == "pi at work")

            window.write(Self.report("done", app: "pi"))

            await waitUntil(timeout: .seconds(20)) { Self.status(of: session.id, in: peer)?.first?.state == "done" }

            let done = Self.status(of: session.id, in: peer)?.first

            #expect(done?.state == "done")
            #expect(done?.entered?.count == 2)
            #expect(done?.entered?["working"] == began)
            #expect(done?.entered?["done"] != nil)
            #expect(window.loss == nil)

            window.close()
            _ = await peer.ask(.close(id: 9, session: session.id))
        }
    }

    /// A daemon started again watches the holders it adopts: what their programs
    /// reported is in its snapshot, with the times the daemon before it told, as they
    /// are the holder's.
    @Test func daemonStartedAgainHasTheStatusOfTheHoldersItAdopts() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let socket = folder.url.path + "/d"
            let first = try await sandbox.startDaemon(catalog: catalog.url.path, socket: socket)
            let peer = try await CatalogSessions.subscriber(of: first)
            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)
            let window = try await Self.window(on: session.socket, sandbox)

            window.write(Self.report("blocked", app: "claude"))

            await waitUntil(timeout: .seconds(20)) { Self.status(of: session.id, in: peer) != nil }

            let told = try #require(Self.status(of: session.id, in: peer))

            #expect(Self.untimed(told) == [CatalogProgramStatus(id: "", state: "blocked", app: "claude")])
            #expect(told.first?.entered?.keys.sorted() == ["blocked"])

            SystemByHand.kill(first.pid, SIGKILL)
            _ = await first.exitStatus()
            unlink(socket)

            let second = try await sandbox.startDaemon(catalog: catalog.url.path, socket: socket)

            var snapshot: CatalogEvent?

            // The new daemon adopts the holder at its first look, and watches it.
            for _ in 0..<60 {
                snapshot = try await CatalogSessions.subscriber(of: second).events.first

                if snapshot?.statuses?[session.id] != nil {
                    break
                }

                try await Task.sleep(for: .milliseconds(500))
            }

            #expect(snapshot?.statuses?[session.id] == told)
            #expect(window.loss == nil)

            window.close()

            let again = try await CatalogSessions.subscriber(of: second)

            _ = await again.ask(.close(id: 4, session: session.id))
        }
    }

    /// The way of the signal a shell's script sends at a prompt, with a real holder:
    /// the shell prints it, here `cat` what was typed into it, the holder's headless
    /// terminal hears it, the holder tells the agent, its watcher, and the agent
    /// looks at that session right then and tells what it found. No look of the
    /// watch that looks now and then is in it: that one is far off here, and the
    /// session came after its first.
    @Test func signalAShellPrintsHasItsSessionLookedAtAtOnce() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)
            let keeper = daemon.catalog.keeper
            let peer = try await daemon.peer()
            let session = UUID().uuidString

            keeper.reports.factsWatcher.every = .seconds(600)
            keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: "/Users/me/work", executable: "/bin/cat", pid: 4321, atPrompt: false) }

            _ = await peer.ask(.subscribe(id: 1, since: 0))
            _ = await peer.ask(.create(id: 2, CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000001", number: 1)))

            #expect(await peer.ask(.create(id: 3, session: session, in: "0C1D2E3F-0000-4000-8000-000000000001"))?.status == SessionExitStatus.done)

            let socket = try #require(daemon.kept.session(session)?.socket)

            sandbox.sockets.append(socket)

            await waitUntil(timeout: .seconds(20)) { daemon.holders?.statusWatches[socket] != nil }

            let window = HolderWindow(transport: try sandbox.transport(to: socket), hello: .current)

            window.resize(to: .sample)

            await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

            let looks = keeper.reports.factsWatcher.lookCount

            #expect(!peer.events.contains { $0.facts?[session] != nil })

            window.write((PromptSignal.bytes + [0x0A])[...])

            await waitUntil(timeout: .seconds(20)) { peer.events.contains { $0.facts?[session] != nil } }

            #expect(peer.events.compactMap { $0.facts?[session]?.directory } == ["/Users/me/work"])
            #expect(keeper.reports.factsWatcher.lookCount == looks)
            #expect(window.loss == nil)

            window.close()
            _ = await peer.ask(.close(id: 9, session: session))
            await daemon.end()
        }
    }

    /// A holder whose command line does not say it takes watchers, as one of an
    /// agent before them, is adopted and not dialled: its window stays, and its
    /// session has no status, which is no fault.
    @Test func holderThatTakesNoWatcherIsNotDialled() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let planted = try await HolderReconcilingTests.plant(in: folder, sandbox)
            let window = try await Self.window(on: planted.socket, sandbox)
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)
            let holders = try #require(daemon.holders)
            let found = try #require(ProgramProcesses.holders(inside: folder.url.path)?.first)

            #expect(found.isWatchable)

            let older = HolderProcess(pid: found.pid, socket: found.socket, started: found.started, executable: found.executable)

            holders.adopt(older)

            #expect(holders.statusWatches[planted.socket] == nil)

            try await Task.sleep(for: .milliseconds(300))

            #expect(window.loss == nil)

            window.close()
            await daemon.end()
        }
    }
}
