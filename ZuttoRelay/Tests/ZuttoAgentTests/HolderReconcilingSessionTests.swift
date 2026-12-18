//
//  HolderReconcilingSessionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the reconciler does to a session the catalog has, served in the test's own
/// process with real holders and no grace (`HolderReconcilingTests`): a socket
/// another program serves, an ended session whose holder runs, a running one whose
/// holder went while no agent ran, and a look that cannot tell what runs.
@Suite(.serialized)
@MainActor
struct HolderReconcilingSessionTests {
    /// A catalog with one session, running or ended for a reason, whose holder is
    /// gone.
    private static func catalog(withSession id: String, ended: Bool = false, because reason: CatalogEndReason = .lost) async throws -> TemporaryFolder {
        let folder = try TemporaryFolder.short()
        let daemon = try ServedCatalog(in: folder)
        let peer = try await daemon.peer()
        let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: id, in: workspace))

        var changed = daemon.kept

        if ended, let event = changed.end(session: id, because: reason) {
            _ = daemon.catalog.keeper.commit(changed, events: [event])
        }

        await daemon.end()

        return folder
    }

    /// A socket that another program serves, `zutto-session` here, is not this
    /// agent's to judge: its session stays running and the process is left.
    @Test func sessionWhoseSocketAnotherProgramServesIsLeft() async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id)

        try await SessionSandbox.run { sandbox in
            let other = try await sandbox.start(on: folder.url.path + "/" + id)
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)

            daemon.catalog.look()

            #expect(ProgramProcesses.holders(inside: folder.url.path)?.map(\.pid) == [other.pid])
            #expect(daemon.kept.session(id)?.state == .running)
            #expect(sandbox.isAlive(other.pid))
            #expect(SocketByHand.isSocket(at: other.socket))

            await daemon.end()
        }
    }

    /// An ended session whose holder runs after all runs again, and its holder is
    /// watched.
    @Test func endedSessionWhoseHolderRunsIsRestartedAndAdopted() async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id, ended: true)

        try await SessionSandbox.run { sandbox in
            let holder = try await HolderReconcilingTests.plant(in: folder, named: id, sandbox)
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)

            daemon.catalog.look()

            #expect(daemon.kept.session(id)?.state == .running)
            let found = try #require(ProgramProcesses.holders(inside: folder.url.path)?.first)

            #expect(found.pid == holder.pid)
            #expect(daemon.holders?.known(at: holder.socket) == .running(found))
            #expect(sandbox.isAlive(holder.pid))

            await daemon.end()
        }
    }

    /// A running session whose holder went while no agent ran, as after the Mac
    /// restarted, is ended as lost by the first look and started again by the
    /// agent, with a holder of its own that listens; and so is one an agent before
    /// found lost.
    @Test(arguments: [false, true])
    func sessionLostBeforeTheStartIsStartedAgain(endedBefore: Bool) async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id, ended: endedBefore)

        try await SessionSandbox.run { _ in
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)

            daemon.catalog.keeper.lostRestarts.pause = { _ in }

            // Ended as lost, then restarted.
            await waitUntil(timeout: .seconds(20)) { daemon.kept.revision == 4 }

            let socket = try #require(daemon.kept.session(id)?.socket)

            #expect(daemon.kept.session(id)?.state == .running)
            #expect(ProgramProcesses.holders(inside: folder.url.path)?.map(\.socket) == [socket])
            #expect(SocketByHand.isSocket(at: socket))

            let peer = try await daemon.peer()

            _ = await peer.ask(.close(id: 3, session: id))

            await waitUntil(timeout: .seconds(20)) { ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true }

            peer.close()
            await daemon.end()
        }
    }

    /// A session an agent ended to start it again, as one from before an update, and
    /// did not start again before it ended is started again at a real start, as a
    /// lost one is; in a catalog taken over it waits for the person.
    @Test(arguments: [true, false])
    func sessionEndedAsRenewingIsStartedAgainAtARealStart(restartsLost: Bool) async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id, ended: true, because: .renewing)

        try await SessionSandbox.run { _ in
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)

            daemon.catalog.keeper.lostRestarts.pause = { _ in }
            daemon.catalog.reconciler?.restartsLost = restartsLost
            daemon.catalog.look()

            guard restartsLost else {
                #expect(daemon.kept.session(id)?.state == .ended)
                #expect(daemon.kept.session(id)?.endReason == .renewing)
                #expect(daemon.catalog.keeper.isDoneRestarting)

                await daemon.end()

                return
            }

            await waitUntil(timeout: .seconds(20)) { daemon.kept.revision == 4 }

            let socket = try #require(daemon.kept.session(id)?.socket)

            #expect(daemon.kept.session(id)?.state == .running)
            #expect(ProgramProcesses.holders(inside: folder.url.path)?.map(\.socket) == [socket])

            let peer = try await daemon.peer()

            _ = await peer.ask(.close(id: 3, session: id))

            await waitUntil(timeout: .seconds(20)) { ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true }

            peer.close()
            await daemon.end()
        }
    }

    /// In a catalog taken over from an agent that ran, a session lost meanwhile is
    /// ended and waits for the person: it was lost under that agent.
    @Test func sessionLostInACatalogTakenOverStaysEnded() async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id)
        let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)

        daemon.catalog.reconciler?.restartsLost = false
        daemon.catalog.look()

        #expect(daemon.kept.session(id)?.state == .ended)
        #expect(daemon.catalog.keeper.isDoneRestarting)
        #expect(ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true)

        await daemon.end()
    }

    /// A look that cannot tell what runs decides nothing: a session without a
    /// holder is not ended.
    @Test func lookThatCannotTellWhatRunsChangesNothing() async throws {
        let id = UUID().uuidString
        let folder = try await Self.catalog(withSession: id)
        let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders) { _ in nil }

        daemon.catalog.look()

        #expect(daemon.kept.session(id)?.state == .running)
        #expect(daemon.kept.revision == 2)

        await daemon.end()
    }
}
