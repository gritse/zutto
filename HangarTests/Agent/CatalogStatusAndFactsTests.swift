//
//  CatalogStatusAndFactsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the keeper keeps beside the catalog, served in the test's own process with
/// holders that start nothing (`FakeHolding`) and a look at a holder the test
/// answers: statuses and titles gathered into `status` events and forgotten with
/// their session, what runs in a session looked at only while anyone subscribes,
/// the directory kept without a revision, a session closed when its shell ended by
/// itself, and the command that resumes Claude Code typed into a restarted session.
@Suite(.serialized)
@MainActor
struct CatalogStatusAndFactsTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    private struct Served {
        let daemon: ServedCatalog
        let peer: CatalogPeer
        let session: String
        let socket: String

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }
    }

    /// A catalog with one session whose holder runs, asked for by a peer that has
    /// not subscribed.
    private func served(facts: CatalogFacts = CatalogFacts(directory: "/tmp", executable: "/bin/sleep", pid: 4321, atPrompt: false)) async throws -> Served {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        let socket = try #require(daemon.kept.session(session)?.socket)
        let keeper = daemon.catalog.keeper

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Hangar Agent")
        keeper.lookAtHolder = { _ in facts }
        keeper.factsWatcher.every = .milliseconds(50)
        keeper.statusPause = .milliseconds(20)

        return Served(daemon: daemon, peer: peer, session: session, socket: socket)
    }

    private func subscribe(_ peer: CatalogPeer) async {
        _ = await peer.ask(.subscribe(id: 10, since: 0))
    }

    /// Changes of the moment are told in one `status` event; a session that closes
    /// is forgotten, and a later snapshot has nothing of it.
    @Test func statusesAndTitlesAreToldTogetherAndForgottenWithTheirSession() async throws {
        let served = try await served()

        await subscribe(served.peer)

        let working = CatalogProgramStatus(id: "", state: "working", app: "claude")

        served.keeper.heard(.status([working]), on: served.socket)
        served.keeper.heard(.title("claude at work"), on: served.socket)

        await waitUntil { served.peer.events.contains { $0.event == CatalogEvent.statusWord && $0.titles != nil } }

        let told = served.peer.events.filter { $0.event == CatalogEvent.statusWord && $0.titles != nil }

        #expect(told.count == 1)
        #expect(told.first?.statuses == [served.session: [working]])
        #expect(told.first?.titles == [served.session: "claude at work"])

        _ = await served.peer.ask(.close(id: 3, session: served.session))

        #expect(served.keeper.statuses.isEmpty)
        #expect(served.keeper.titles.isEmpty)

        let later = try await served.daemon.peer()

        await subscribe(later)

        #expect(later.events.first?.statuses == [:])

        await served.daemon.end()
    }

    /// Nobody subscribes: nothing is looked at. The first subscriber starts the
    /// looks and hears what they find; when the last goes, they stop.
    @Test func sessionsAreLookedAtOnlyWhileAnyoneSubscribes() async throws {
        let served = try await served()
        let watcher = served.keeper.factsWatcher

        try await Task.sleep(for: .milliseconds(300))

        #expect(watcher.lookCount == 0)
        #expect(!watcher.isWatching)

        await subscribe(served.peer)

        await waitUntil { served.peer.events.contains { $0.facts?[served.session]?.executable == "/bin/sleep" } }

        #expect(served.peer.events.contains { $0.facts?[served.session]?.executable == "/bin/sleep" })
        #expect(watcher.isWatching)

        served.peer.close()

        await waitUntil { !watcher.isWatching }

        let looks = watcher.lookCount

        try await Task.sleep(for: .milliseconds(300))

        #expect(!watcher.isWatching)
        #expect(watcher.lookCount == looks)
        #expect(served.keeper.facts.isEmpty)

        await served.daemon.end()
    }

    /// The directory a shell is in is kept without a revision, and written a while
    /// later: a new shell of the session starts there.
    @Test func directoryIsKeptWithoutARevision() async throws {
        let served = try await served(facts: CatalogFacts(directory: "/private/tmp", executable: "/bin/zsh", pid: 4321, atPrompt: true))
        let revision = served.daemon.kept.revision

        served.keeper.directoryPause = .milliseconds(100)

        await subscribe(served.peer)

        await waitUntil { served.daemon.kept.session(served.session)?.directory == "/private/tmp" }

        #expect(served.daemon.kept.revision == revision)
        #expect(!served.peer.events.contains { $0.event == CatalogEvent.sessionChangedWord })

        await waitUntil { (try? CatalogFile(place: served.daemon.place).read().session(served.session)?.directory) == "/private/tmp" }

        #expect(try CatalogFile(place: served.daemon.place).read().session(served.session)?.directory == "/private/tmp")

        await served.daemon.end()
    }

    /// A session whose holder ended after its shell had ended by itself is closed;
    /// one whose holder ended for another reason stays, ended.
    @Test func sessionWhoseShellEndedByItselfIsClosed() async throws {
        let served = try await served()
        var changed = served.daemon.kept

        await subscribe(served.peer)

        let ended = changed.end(session: served.session)

        _ = served.keeper.commit(changed, events: [try #require(ended)])

        served.keeper.heard(.over, on: served.socket)

        #expect(served.daemon.kept.session(served.session)?.state == .ended)

        served.daemon.fakeHolding?.endedByThemselves.insert(served.socket)
        served.keeper.heard(.shellEnded(normally: true), on: served.socket)

        #expect(served.daemon.kept.session(served.session) == nil)

        await waitUntil { served.peer.events.last?.event == CatalogEvent.sessionClosedWord }

        #expect(served.peer.events.last?.event == CatalogEvent.sessionClosedWord)

        await served.daemon.end()
    }

    /// A restarted session that ran Claude Code has the command that resumes it
    /// typed into its new shell; Claude Code is started anew for a session that
    /// holds no conversation.
    @Test func restartedSessionResumesItsClaudeCodeSession() async throws {
        let served = try await served()
        let folder = try TemporaryFolder()
        let id = "5d6e7f80-1111-4222-8333-944455556666"

        try FileManager.default.createDirectory(atPath: folder.url.path + "/projects/p", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: folder.url.path + "/projects/p/\(id).jsonl", contents: Data())

        var changed = served.daemon.kept
        let claude = CatalogClaude(id: id, name: "fix the build", configFolder: folder.url.path)
        let events = [changed.set(claude: claude, session: served.session), changed.end(session: served.session)].compactMap { $0 }

        _ = served.keeper.commit(changed, events: events)

        #expect(await served.peer.ask(.restart(id: 4, session: served.session))?.status == SessionExitStatus.done)
        #expect(served.daemon.fakeHolding?.shells.last?.input == "CLAUDE_CONFIG_DIR='\(folder.url.path)' claude --resume \(id)")

        let fresh = CatalogClaude(id: "77777777-1111-4222-8333-944455556666", configFolder: folder.url.path)

        #expect(await CatalogKeeper.resuming(fresh) == "CLAUDE_CONFIG_DIR='\(folder.url.path)' claude")

        await served.daemon.end()
    }
}
