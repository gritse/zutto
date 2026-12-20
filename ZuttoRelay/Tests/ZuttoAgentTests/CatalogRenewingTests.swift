//
//  CatalogRenewingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The sessions from before an update, started again under the agent's own program
/// when the Zutto on its Mac asks (`CatalogKeeper+Renewing.swift`), served in the
/// test's own process with holders that start nothing (`FakeHolding`): answered at
/// once, one at a time, each old holder ended before its new one is started, typed
/// the line that resumes Claude Code as the settings say, and stopped by what stops
/// the lost sessions' restarts.
@Suite(.serialized)
@MainActor
struct CatalogRenewingTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// Running sessions, each in a folder of its own, the second with a Claude Code
    /// session; the holders of those named outdated run another copy's program.
    @MainActor
    private final class Served {
        let daemon: ServedCatalog
        let holding: FakeHolding
        let peer: CatalogPeer
        let sessions: [String]
        let sockets: [String]
        let folders: [String]
        let tracking = LostSessionsCatalog.ResumingTracking()
        var pauses: [Duration] = []

        /// How many holders were started when each old holder was ended.
        var startedAtEachEnd: [Int] = []

        init(daemon: ServedCatalog, holding: FakeHolding, peer: CatalogPeer, sessions: [String], folders: [String]) {
            self.daemon = daemon
            self.holding = holding
            self.peer = peer
            self.sessions = sessions
            self.sockets = sessions.map { daemon.kept.session($0)?.socket ?? "" }
            self.folders = folders
        }

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }

        func socket(_ index: Int) -> String {
            sockets[index]
        }

        /// The sockets started since the setup, and their shells.
        func started() -> [String] {
            Array(holding.started.dropFirst(sessions.count))
        }

        func shells() -> [HolderShell] {
            Array(holding.shells.dropFirst(sessions.count))
        }

        /// The events about sessions told since the setup, as the word and the
        /// session.
        func told() -> [String] {
            peer.events.compactMap { event in
                guard let id = event.session?.id, let index = sessions.firstIndex(of: id) else {
                    return nil
                }

                let reason = event.session?.endReason.map { " " + $0.rawValue } ?? ""

                return "\(event.event) \(index)\(reason)"
            }
        }

        func session(_ index: Int) -> CatalogSession? {
            daemon.kept.session(sessions[index])
        }

        /// How many pings were asked, for their ids.
        private var pings = 0

        /// Waits until the renewal is over and every event it told has arrived: the
        /// reply to a ping comes after them on the connection.
        func settle() async {
            await waitUntil(timeout: .seconds(30)) { !keeper.isRenewing }

            pings += 1
            _ = await peer.ask(.ping(id: 900 + pings))
        }
    }

    private func served(_ count: Int = 4, outdated: Set<Int> = [0, 1, 2], missingFolder: Int? = nil) async throws -> Served {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let sessions = (0..<count).map { _ in UUID().uuidString }
        let folders = sessions.indices.map { daemon.folder.url.path + "/\($0)" }

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

        for (index, session) in sessions.enumerated() {
            if index != missingFolder {
                try FileManager.default.createDirectory(atPath: folders[index], withIntermediateDirectories: true)
            }

            _ = await peer.ask(.create(id: 2 + index, session: session, in: Self.workspace, directory: folders[index]))
        }

        let served = Served(daemon: daemon, holding: try #require(daemon.fakeHolding), peer: peer, sessions: sessions, folders: folders)
        var changed = daemon.kept

        if let event = changed.set(claude: CatalogClaude(id: "11111111-2222-4333-8444-555566667777"), session: sessions[1]) {
            _ = served.keeper.commit(changed, events: [event])
        }

        for index in sessions.indices {
            let socket = served.socket(index)

            served.holding.running[socket] = HolderProcess(pid: 4000 + Int32(index), socket: socket, started: 1, executable: "/old/Zutto Agent")

            if outdated.contains(index) {
                served.holding.outdated.insert(socket)
            }
        }

        served.keeper.reports.tracking = served.tracking
        served.keeper.reports.lookAtHolder = { _ in CatalogFacts(executable: "/bin/zsh", atPrompt: true) }
        served.keeper.reports.factsWatcher.every = .milliseconds(50)
        served.keeper.lostRestarts.pause = { [weak served] in served?.pauses.append($0) }
        served.holding.whileEndingAll = { [weak served] in
            served?.startedAtEachEnd.append(served?.started().count ?? -1)
        }

        _ = await peer.ask(.subscribe(id: 20, since: 0))

        return served
    }

    /// The outdated sessions alone are started again, in the catalog's order, each
    /// told ended as `renewing` and then restarted, its old holder ended before its
    /// new one is asked for, in its folder, the one with Claude Code typed the line
    /// that resumes it, the same pauses between two as the lost sessions have.
    @Test func outdatedSessionsAreStartedAgainOneAtATime() async throws {
        let served = try await served()

        #expect(await served.peer.ask(.restartOutdated(id: 30))?.status == SessionExitStatus.done)

        await served.settle()

        #expect(served.told() == [
            "session_ended 0 renewing", "session_restarted 0",
            "session_ended 1 renewing", "session_restarted 1",
            "session_ended 2 renewing", "session_restarted 2",
        ])
        #expect(served.started() == [served.socket(0), served.socket(1), served.socket(2)])
        #expect(served.holding.ended == [0, 0, 1, 1, 2, 2].map(served.socket))
        #expect(served.startedAtEachEnd == [0, 1, 2])
        #expect(served.shells().map(\.directory) == Array(served.folders.prefix(3)))
        #expect(served.shells().map(\.input) == [nil, "resume 11111111-2222-4333-8444-555566667777", nil])
        #expect(served.pauses == [LostRestarts.spacing, LostRestarts.resumeSpacing])
        #expect(served.sessions.map { served.daemon.kept.session($0)?.state } == [.running, .running, .running, .running])
        #expect(served.holding.outdated.isEmpty)

        await served.daemon.end()
    }

    /// A `restart` with `outdated` beside a folder (0.1.6) is about the folder, which
    /// it is no change to: refused with 64, and nothing is started again.
    @Test func aRestartOfOutdatedSessionsThatNamesAFolderIsRefused() async throws {
        let served = try await served()
        var request = CatalogRequest.restartOutdated(id: 30)

        request.folder = CatalogSamples.folderID

        #expect(await served.peer.ask(request)?.status == SessionExitStatus.usage)

        await served.settle()

        #expect(!served.keeper.isRenewing)
        #expect(served.told().isEmpty)
        #expect(served.started().isEmpty)

        await served.daemon.end()
    }

    /// With the setting off, nothing is typed; a session whose folder is gone starts
    /// at home, typed nothing.
    @Test func settingOffAndFolderGoneTypeNothing() async throws {
        let served = try await served(3, outdated: [1, 2], missingFolder: 2)

        _ = await served.peer.ask(.settings(id: 29, CatalogSettings(resumeClaude: false)))
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await served.settle()

        #expect(served.shells().map(\.directory) == [served.folders[1], nil])
        #expect(served.shells().map(\.input) == [nil, nil])
        #expect(!served.tracking.asked)

        await served.daemon.end()
    }

    /// While its new holder is asked for, the session is ended as `renewing`, as a
    /// late subscriber's snapshot has it; what is asked meanwhile is answered, and a
    /// `restart` of it is done with no event.
    @Test func sessionBeingStartedAgainIsEndedAndLeftToTheRenewal() async throws {
        let served = try await served()

        served.holding.holdsStarts = true

        #expect(await served.peer.ask(.restartOutdated(id: 30))?.status == SessionExitStatus.done)

        await waitUntil(timeout: .seconds(30)) { served.holding.startsWaiting == 1 }

        #expect(served.session(0)?.state == .ended)
        #expect(served.session(0)?.endReason == .renewing)
        #expect(served.keeper.renewals.current == served.sessions[0])
        #expect(await served.peer.ask(.ping(id: 31))?.status == SessionExitStatus.done)

        let late = try await served.daemon.peer()

        _ = await late.ask(.subscribe(id: 1, since: 0))

        #expect(late.events.first?.sessions?.first { $0.id == served.sessions[0] }?.endReason == .renewing)

        let told = served.told()

        #expect(await served.peer.ask(.restart(id: 32, session: served.sessions[0]))?.status == SessionExitStatus.done)
        #expect(served.told() == told)
        #expect(served.started().count == 1)

        served.holding.releaseStarts()

        await served.settle()

        #expect(served.started().count == 3)

        late.close()
        await served.daemon.end()
    }

    /// A session closed while it waits for its turn, or while it is being started
    /// again, is closed, and not started again.
    @Test func closedSessionsAreNotStartedAgain() async throws {
        let served = try await served()

        served.holding.holdsStarts = true
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await waitUntil(timeout: .seconds(30)) { served.holding.startsWaiting == 1 }

        _ = await served.peer.ask(.close(id: 31, session: served.sessions[0]))
        _ = await served.peer.ask(.close(id: 32, session: served.sessions[2]))

        served.holding.releaseStarts()

        await served.settle()

        #expect(served.session(0) == nil)
        #expect(served.session(2) == nil)
        #expect(served.started() == [served.socket(0), served.socket(1)])
        #expect(served.told().filter { $0.hasPrefix("session_restarted") } == ["session_restarted 1"])

        await served.daemon.end()
    }

    /// A session closed while the line that resumes it is looked for gets no holder:
    /// whether it still waits to start again is asked after that wait.
    @Test func sessionClosedWhileItsLineIsLookedForGetsNoHolder() async throws {
        let served = try await served()

        served.tracking.whileResuming = { session in
            guard session.id == served.sessions[0] else {
                return
            }

            _ = await served.peer.ask(.close(id: 31, session: session.id))
        }

        _ = await served.peer.ask(.restartOutdated(id: 30))

        await served.settle()

        #expect(served.session(0) == nil)
        #expect(served.started() == [served.socket(1), served.socket(2)])
        #expect(served.told().filter { $0.hasPrefix("session_restarted") } == ["session_restarted 1", "session_restarted 2"])

        await served.daemon.end()
    }

    /// The end is committed and the old holder told to end in one synchronous
    /// stretch: nothing that runs in between, as a look would, finds the session
    /// ended while its holder is not being ended.
    @Test func endIsCommittedAndTheHolderEndedInOneStretch() async throws {
        let served = try await served(2, outdated: [0])
        let socket = served.socket(0)

        // Runs whenever the keeper lets anything else run, until the holder was
        // told to end.
        let watching = Task { @MainActor in
            var endedWithItsHolderRunning = false

            while !served.holding.ended.contains(socket) {
                if served.session(0)?.endReason == .renewing {
                    endedWithItsHolderRunning = true
                }

                await Task.yield()
            }

            return endedWithItsHolderRunning
        }

        await Task.yield()

        _ = await served.peer.ask(.restartOutdated(id: 30))

        #expect(await watching.value == false)

        await served.settle()

        #expect(served.told().prefix(2) == ["session_ended 0 renewing", "session_restarted 0"])

        await served.daemon.end()
    }

    /// A second ask while one is under way changes nothing: each session is started
    /// again once. With none outdated, it is done, and nothing is told.
    @Test func secondAskJoinsAndNoneOutdatedIsDone() async throws {
        let served = try await served()

        served.holding.holdsStarts = true
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await waitUntil(timeout: .seconds(30)) { served.holding.startsWaiting == 1 }

        #expect(await served.peer.ask(.restartOutdated(id: 31))?.status == SessionExitStatus.done)

        served.holding.releaseStarts()

        await served.settle()

        #expect(served.told().filter { $0.hasPrefix("session_restarted") } == ["session_restarted 0", "session_restarted 1", "session_restarted 2"])

        let told = served.told()

        #expect(await served.peer.ask(.restartOutdated(id: 32))?.status == SessionExitStatus.done)
        #expect(!served.keeper.isRenewing)
        #expect(served.told() == told)
        #expect(served.started().count == 3)

        await served.daemon.end()
    }

    /// Ending every session while it is under way closes them all, and nothing is
    /// started after it; asked while every session is being ended, it is refused.
    @Test func endingEverythingStopsIt() async throws {
        let served = try await served()
        let other = try await served.daemon.peer()
        var asked: CatalogReply?

        served.holding.holdsStarts = true
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await waitUntil(timeout: .seconds(30)) { served.holding.startsWaiting == 1 }

        served.holding.whileEndingAll = {
            if asked == nil {
                asked = await other.ask(.restartOutdated(id: 1))
            }
        }

        #expect(await served.peer.ask(.end(id: 31, all: true))?.status == SessionExitStatus.done)
        #expect(asked?.status == CatalogReply.notApplicableStatus)

        served.holding.releaseStarts()

        await served.settle()

        #expect(served.daemon.kept.sessions.isEmpty)
        #expect(served.started().count == 1)
        #expect(served.told().filter { $0.hasPrefix("session_restarted") }.isEmpty)

        other.close()
        await served.daemon.end()
    }

    /// A holder that does not start leaves its session ended as `renewing`, and the
    /// next one is started again all the same.
    @Test func sessionWhoseHolderDoesNotStartStaysEnded() async throws {
        let served = try await served(3, outdated: [0, 2])

        served.holding.outcome = .failed(SessionExitStatus.noSession, "no")
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await served.settle()

        #expect(served.started() == [served.socket(0), served.socket(2)])
        #expect(served.session(0)?.endReason == .renewing)
        #expect(served.session(2)?.endReason == .renewing)
        #expect(served.session(1)?.state == .running)

        await served.daemon.end()
    }

    /// When the end cannot be written, no holder is ended and nothing more is done.
    @Test func endThatCannotBeWrittenStopsIt() async throws {
        let served = try await served()

        chmod(served.daemon.place.folder, 0o500)

        _ = await served.peer.ask(.restartOutdated(id: 30))

        await served.settle()

        #expect(served.holding.ended.isEmpty)
        #expect(served.started().isEmpty)
        #expect(served.session(0)?.state == .running)

        chmod(served.daemon.place.folder, 0o700)
        await served.daemon.end()
    }

    /// The old shell's end, heard while its session is ended as `renewing`, does not
    /// close the session.
    @Test func oldShellsEndDoesNotCloseTheSession() async throws {
        let served = try await served()

        served.holding.holdsStarts = true
        _ = await served.peer.ask(.restartOutdated(id: 30))

        await waitUntil(timeout: .seconds(30)) { served.holding.startsWaiting == 1 }

        served.holding.endedByThemselves.insert(served.socket(0))
        served.keeper.heard(.shellEnded(normally: true), on: served.socket(0))
        served.keeper.heard(.over, on: served.socket(0))

        #expect(served.session(0)?.endReason == .renewing)

        served.holding.endedByThemselves = []
        served.holding.releaseStarts()

        await served.settle()

        #expect(served.session(0)?.state == .running)

        await served.daemon.end()
    }

    /// A session whose holder runs another copy's program has `outdated` in its
    /// facts; once it is started again, the look says nothing of it.
    @Test func factsSayWhichSessionsAreOutdated() async throws {
        let served = try await served(2, outdated: [0])

        await waitUntil(timeout: .seconds(30)) { served.peer.events.contains { $0.facts?[served.sessions[0]]?.outdated == true } }

        #expect(served.peer.events.contains { $0.facts?[served.sessions[0]]?.outdated == true })
        #expect(served.keeper.reports.facts[served.sessions[1]]?.outdated == nil)

        _ = await served.peer.ask(.restartOutdated(id: 30))

        await served.settle()

        #expect(served.keeper.reports.facts[served.sessions[0]]?.outdated == nil)
        #expect(served.peer.events.last { $0.facts?[served.sessions[0]] != nil }?.facts?[served.sessions[0]]?.outdated == nil)

        await served.daemon.end()
    }
}
