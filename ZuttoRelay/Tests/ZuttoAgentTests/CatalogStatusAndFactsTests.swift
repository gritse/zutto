//
//  CatalogStatusAndFactsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    @MainActor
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

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.lookAtHolder = { _ in facts }
        keeper.reports.factsWatcher.every = .milliseconds(50)
        keeper.reports.statusPause = .milliseconds(20)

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

        #expect(served.keeper.reports.statuses.isEmpty)
        #expect(served.keeper.reports.titles.isEmpty)

        let later = try await served.daemon.peer()

        await subscribe(later)

        #expect(later.events.first?.statuses == [:])

        await served.daemon.end()
    }

    private func statuses(told peer: CatalogPeer) -> [[String: [CatalogProgramStatus]]] {
        peer.events.compactMap { $0.event == CatalogEvent.statusWord ? $0.statuses : nil }.filter { !$0.isEmpty }
    }

    /// When each state of a record began is told as the holder's watch says it, in
    /// the event and in a later snapshot: the times of the states this build knows,
    /// each after 1970.
    @Test func timesAStateBeganAreInTheEventAndInALaterSnapshot() async throws {
        let served = try await served()

        await subscribe(served.peer)

        let said = ["working": 1_798_113_000_000, "done": 1_798_113_600_000, "paused": 1_798_113_300_000, "idle": 0]
        let kept = CatalogProgramStatus(id: "", state: "done", app: "claude", entered: ["working": 1_798_113_000_000, "done": 1_798_113_600_000])

        served.keeper.heard(.status([CatalogProgramStatus(id: "", state: "done", app: "claude", entered: said)]), on: served.socket)

        await waitUntil { !statuses(told: served.peer).isEmpty }

        #expect(statuses(told: served.peer) == [[served.session: [kept]]])

        let later = try await served.daemon.peer()

        await subscribe(later)

        #expect(later.events.first?.statuses == [served.session: [kept]])

        // The next state, with its time: the earlier times are still there.
        var idle = kept

        idle.state = "idle"
        idle.entered?["idle"] = 1_798_113_900_000
        served.keeper.heard(.status([idle]), on: served.socket)

        await waitUntil { statuses(told: served.peer).count == 2 }

        #expect(statuses(told: served.peer).last == [served.session: [idle]])

        await served.daemon.end()
    }

    /// A report that says what the session has already is told to nobody: the same
    /// records again, and the same records in another order, as a program that
    /// reports again moves its record to the end of the list. A record that changed
    /// is told, with the list as it is then.
    @Test func sameRecordsAgainOrInAnotherOrderAreToldToNobody() async throws {
        let served = try await served()

        await subscribe(served.peer)

        let program = CatalogProgramStatus(id: "", state: "working", app: "claude", entered: ["working": 1000])
        let task = CatalogProgramStatus(id: "task/1", state: "blocked", entered: ["working": 1500, "blocked": 2000])

        served.keeper.heard(.status([program, task]), on: served.socket)

        await waitUntil { !statuses(told: served.peer).isEmpty }

        served.keeper.heard(.status([program, task]), on: served.socket)
        served.keeper.heard(.status([task, program]), on: served.socket)

        // Nothing is on its way: a status is told 20 ms after it changed.
        try await Task.sleep(for: .milliseconds(500))

        #expect(statuses(told: served.peer) == [[served.session: [program, task]]])

        var done = program

        done.state = "done"
        done.entered?["done"] = 3000
        served.keeper.heard(.status([task, done]), on: served.socket)

        await waitUntil { statuses(told: served.peer).count == 2 }

        #expect(statuses(told: served.peer).last == [served.session: [task, done]])

        // The same record twice is not the same as once with another.
        served.keeper.heard(.status([task, task]), on: served.socket)

        await waitUntil { statuses(told: served.peer).count == 3 }

        #expect(statuses(told: served.peer).last == [served.session: [task, task]])

        await served.daemon.end()
    }

    /// A time that is another is news, also when nothing else of the record changed:
    /// a holder's watch that was lost comes back with what the holder says now.
    @Test func recordThatDiffersInItsTimesAloneIsTold() async throws {
        let served = try await served()

        await subscribe(served.peer)

        let timed = CatalogProgramStatus(id: "", state: "done", app: "claude", entered: ["done": 2000])
        let untimed = CatalogProgramStatus(id: "", state: "done", app: "claude")

        served.keeper.heard(.status([timed]), on: served.socket)

        await waitUntil { statuses(told: served.peer).count == 1 }

        served.keeper.heard(.status([untimed]), on: served.socket)

        await waitUntil { statuses(told: served.peer).count == 2 }

        #expect(statuses(told: served.peer) == [[served.session: [timed]], [served.session: [untimed]]])

        await served.daemon.end()
    }

    /// Whose window shows a session is told at once when one comes; that none does
    /// only once it has held a while, so a window back in time tells nothing. A later
    /// snapshot has it.
    @Test func whoseWindowShowsASessionIsToldAndNoWindowOnlyOnceItHeld() async throws {
        let served = try await served()

        served.keeper.reports.windowPause = .milliseconds(300)
        await subscribe(served.peer)

        let windows: () -> [[String: String]] = {
            served.peer.events.compactMap { $0.event == CatalogEvent.statusWord ? $0.windows : nil }
        }

        served.keeper.heard(.window("A"), on: served.socket)

        await waitUntil { windows().count == 1 }

        // Gone and back within the pause: nothing.
        served.keeper.heard(.window(""), on: served.socket)
        served.keeper.heard(.window("A"), on: served.socket)
        try await Task.sleep(for: .milliseconds(500))

        #expect(windows() == [[served.session: "A"]])

        served.keeper.heard(.window(""), on: served.socket)
        try await Task.sleep(for: .milliseconds(100))

        #expect(windows().count == 1)

        await waitUntil { windows().count == 2 }

        #expect(windows().last == [served.session: ""])

        let later = try await served.daemon.peer()

        await subscribe(later)

        #expect(later.events.first?.windows == [served.session: ""])

        await served.daemon.end()
    }

    /// A holder that had a window and ended shows none, told at once. A watch lost
    /// while its holder runs leaves it not known, and tells nothing; the status that
    /// follows a replay names only the sessions whose windows are known; a closed
    /// session is forgotten with its window.
    @Test func windowOfAHolderThatEndedOrIsNotWatchedAnyMore() async throws {
        let served = try await served()

        served.keeper.reports.windowPause = .seconds(30)
        await subscribe(served.peer)

        let windows: () -> [[String: String]] = {
            served.peer.events.compactMap { $0.event == CatalogEvent.statusWord ? $0.windows : nil }
        }

        served.keeper.heard(.window("A"), on: served.socket)
        await waitUntil { windows().count == 1 }

        // The watch is lost, the holder runs.
        served.keeper.heard(.over, on: served.socket)
        try await Task.sleep(for: .milliseconds(200))

        #expect(served.keeper.reports.windows[served.session] == nil)
        #expect(windows().count == 1)
        #expect(served.keeper.everyStatus.windows == nil)

        // Watched again; then the holder ends.
        served.keeper.heard(.window("A"), on: served.socket)

        #expect(served.keeper.everyStatus.windows == [served.session: "A"])

        served.daemon.fakeHolding?.running[served.socket] = nil
        served.keeper.heard(.over, on: served.socket)

        await waitUntil { windows().count == 2 }

        #expect(windows().last == [served.session: ""])

        // A pending "none" goes with its session.
        served.keeper.heard(.window("B"), on: served.socket)
        served.keeper.heard(.window(""), on: served.socket)

        #expect(served.keeper.reports.windowLeaving[served.session] != nil)

        _ = await served.peer.ask(.close(id: 3, session: served.session))

        #expect(served.keeper.reports.windows.isEmpty)
        #expect(served.keeper.reports.windowLeaving.isEmpty)

        await served.daemon.end()
    }

    /// A session whose end is committed has no window, told at once, before or
    /// without its holder's watch's end.
    @Test func sessionThatEndedHasNoWindow() async throws {
        let served = try await served()

        served.keeper.reports.windowPause = .seconds(30)
        await subscribe(served.peer)

        served.keeper.heard(.window("A"), on: served.socket)
        await waitUntil { served.peer.events.contains { $0.windows == [served.session: "A"] } }

        let session = try #require(served.daemon.kept.session(served.session))

        served.keeper.noWindow(inWhatEndedIn: [.session(CatalogEvent.sessionEndedWord, session, revision: 9)])

        await waitUntil { served.peer.events.contains { $0.windows == [served.session: ""] } }

        #expect(served.peer.events.compactMap(\.windows) == [[served.session: "A"], [served.session: ""]])

        await served.daemon.end()
    }

    /// Nobody subscribes: nothing is looked at. The first subscriber starts the
    /// looks and hears what they find; when the last goes, they stop.
    @Test func sessionsAreLookedAtOnlyWhileAnyoneSubscribes() async throws {
        let served = try await served()
        let watcher = served.keeper.reports.factsWatcher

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
        #expect(served.keeper.reports.facts.isEmpty)

        await served.daemon.end()
    }

    /// The agent tells a title a while after it changed, and tells it as it is then:
    /// one that a holder told and took back within that while is told to no
    /// subscriber, so the agent's own pause never shows a name that is gone. A status
    /// that comes meanwhile is told soon, and the title with it, as it is.
    @Test func titleTakenBackBeforeItWasToldIsToldToNoSubscriber() async throws {
        let served = try await served()

        await subscribe(served.peer)

        // In one stretch: nothing is told between them.
        served.daemon.fakeHolding?.whenHeard?(served.socket, .title("make"))
        served.daemon.fakeHolding?.whenHeard?(served.socket, .title(""))
        served.daemon.fakeHolding?.whenHeard?(served.socket, .status([CatalogProgramStatus(id: "", state: "working", app: "pi")]))

        await waitUntil { served.peer.events.contains { $0.statuses?[served.session] != nil } }

        #expect(served.peer.events.contains { $0.statuses?[served.session] != nil })
        #expect(!served.peer.events.contains { $0.titles?[served.session] == "make" })

        await served.daemon.end()
    }

    /// A holder that says its shell may be in another folder, as a shell with Zutto's
    /// script does at each prompt, has that session looked at right then, not at the
    /// next look: the folder is told in a `facts` event for that session alone, and
    /// kept without a revision. A look that finds nothing new tells nothing, and a
    /// word about a socket that is no session's is dropped.
    @Test func sessionIsLookedAtAtOnceWhenItsShellSaysItMayBeElsewhere() async throws {
        let served = try await served(facts: CatalogFacts(directory: "/Users/me", executable: "/bin/zsh", pid: 4321, atPrompt: true))
        let watcher = served.keeper.reports.factsWatcher
        let other = UUID().uuidString

        _ = await served.peer.ask(.create(id: 3, session: other, in: Self.workspace))

        let otherSocket = try #require(served.daemon.kept.session(other)?.socket)

        served.daemon.fakeHolding?.running[otherSocket] = HolderProcess(pid: 4322, socket: otherSocket, started: 1, executable: "/t/Zutto Agent")

        // One look, as the first subscriber comes, and no other for the test's time.
        watcher.every = .seconds(600)

        await subscribe(served.peer)

        await waitUntil { served.peer.events.contains { $0.facts?[served.session]?.directory == "/Users/me" } }

        let looks = watcher.lookCount
        let revision = served.daemon.kept.revision
        let told = served.peer.events.filter { $0.facts != nil }.count

        served.keeper.reports.lookAtHolder = { _ in CatalogFacts(directory: "/private/tmp", executable: "/bin/zsh", pid: 4321, atPrompt: true) }
        served.daemon.fakeHolding?.whenHeard?(served.socket, .directoryReported)

        await waitUntil { served.peer.events.contains { $0.facts?[served.session]?.directory == "/private/tmp" } }

        let facts = served.peer.events.compactMap(\.facts)

        #expect(facts.count == told + 1)
        #expect(facts.last.map { Array($0.keys) } == [served.session])
        #expect(facts.last?[served.session]?.directory == "/private/tmp")
        #expect(watcher.lookCount == looks)
        #expect(served.daemon.kept.session(served.session)?.directory == "/private/tmp")
        #expect(served.daemon.kept.session(other)?.directory == "/Users/me")
        #expect(served.daemon.kept.revision == revision)

        // Nothing new, and a socket that is no session's.
        served.daemon.fakeHolding?.whenHeard?(served.socket, .directoryReported)
        served.daemon.fakeHolding?.whenHeard?(served.socket + "-gone", .directoryReported)

        try await Task.sleep(for: .milliseconds(150))

        #expect(served.peer.events.compactMap(\.facts).count == told + 1)

        await served.daemon.end()
    }

    /// While nobody subscribes nothing is looked at, whatever a holder says: there is
    /// nobody to tell.
    @Test func shellThatSaysItMayBeElsewhereIsNotLookedAtWhileNobodySubscribes() async throws {
        let served = try await served()
        let looked = Collected<Int32>()

        served.keeper.reports.lookAtHolder = { holder in
            looked.add(holder.pid)

            return CatalogFacts(directory: "/private/tmp", executable: "/bin/zsh", pid: 4321, atPrompt: true)
        }

        served.daemon.fakeHolding?.whenHeard?(served.socket, .directoryReported)

        try await Task.sleep(for: .milliseconds(150))

        #expect(looked.all.isEmpty)
        #expect(served.keeper.reports.facts.isEmpty)
        #expect(served.daemon.kept.session(served.session)?.directory == nil)

        await served.daemon.end()
    }

    /// The directory a shell is in is kept without a revision, and written a while
    /// later: a new shell of the session starts there.
    @Test func directoryIsKeptWithoutARevision() async throws {
        let served = try await served(facts: CatalogFacts(directory: "/private/tmp", executable: "/bin/zsh", pid: 4321, atPrompt: true))
        let revision = served.daemon.kept.revision

        served.keeper.reports.directoryPause = .milliseconds(100)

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
        _ = FileManager.default.createFile(atPath: folder.url.path + "/projects/p/\(id).jsonl", contents: Data())

        var changed = served.daemon.kept
        let claude = CatalogClaude(id: id, name: "fix the build", configFolder: folder.url.path)
        let events = [changed.set(claude: claude, session: served.session), changed.end(session: served.session)].compactMap { $0 }

        _ = served.keeper.commit(changed, events: events)

        #expect(await served.peer.ask(.restart(id: 4, session: served.session))?.status == SessionExitStatus.done)
        #expect(served.daemon.fakeHolding?.shells.last?.input == "CLAUDE_CONFIG_DIR='\(folder.url.path)' claude --resume \(id)")

        let fresh = CatalogClaude(id: "77777777-1111-4222-8333-944455556666", configFolder: folder.url.path)

        var freshSession = try #require(served.daemon.kept.session(served.session))

        freshSession.claude = fresh

        #expect(await ClaudeTracking().resumeLine(for: freshSession) == "CLAUDE_CONFIG_DIR='\(folder.url.path)' claude")

        await served.daemon.end()
    }

    /// A tracker whose resume line waits until the test lets it go.
    @MainActor
    private final class HeldTracking: SessionProgramTracking {
        var delay = Duration.milliseconds(10)
        var asked = false
        var release: CheckedContinuation<Void, Never>?

        func asks(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) -> Bool {
            false
        }

        func find(looking look: @escaping @MainActor () -> TrackedSession?) async -> CatalogSession? {
            nil
        }

        func resumeLine(for session: CatalogSession) async -> String? {
            asked = true

            await withCheckedContinuation { release = $0 }

            return "resume it"
        }

        func running() async -> Result<[CatalogClaudeSession], ProgramListingFailure> {
            .success([])
        }
    }

    private func ended(_ served: Served) {
        var changed = served.daemon.kept
        let event = changed.end(session: served.session)

        _ = served.keeper.commit(changed, events: [event].compactMap { $0 })
    }

    /// The line that resumes a session is worked out before its restart is made: no
    /// look meanwhile finds it running without a holder.
    @Test func resumeLineIsWorkedOutBeforeTheRestart() async throws {
        let served = try await served()
        let tracking = HeldTracking()

        served.keeper.reports.tracking = tracking
        ended(served)

        let restart = Task {
            await served.peer.ask(.restart(id: 4, session: served.session))
        }

        await waitUntil { tracking.release != nil }

        #expect(served.daemon.kept.session(served.session)?.state == .ended)

        tracking.release?.resume()

        #expect(await restart.value?.status == SessionExitStatus.done)
        #expect(served.daemon.fakeHolding?.shells.last?.input == "resume it")
        #expect(served.daemon.kept.session(served.session)?.state == .running)

        await served.daemon.end()
    }

    /// A Zutto told not to bring Claude Code sessions back restarts with nothing
    /// typed.
    @Test func restartWithoutResumeTypesNothing() async throws {
        let served = try await served()
        let tracking = HeldTracking()

        served.keeper.reports.tracking = tracking
        ended(served)

        #expect(await served.peer.ask(.restart(id: 4, session: served.session, resume: false))?.status == SessionExitStatus.done)
        #expect(!tracking.asked)
        #expect(served.daemon.fakeHolding?.shells.last?.input == nil)

        await served.daemon.end()
    }

    /// What the holders' watches say first comes before the answer to `subscribe`.
    @Test func firstReportsComeBeforeTheAnswerToSubscribe() async throws {
        let served = try await served()
        let blocked = CatalogProgramStatus(id: "", state: "blocked", app: "test")

        served.daemon.fakeHolding?.whileFirstReportsAwaited = {
            served.keeper.heard(.status([blocked]), on: served.socket)
        }

        _ = await served.peer.ask(.subscribe(id: 10, since: 0))

        #expect(served.peer.events.contains { $0.event == CatalogEvent.statusWord && $0.statuses?[served.session] == [blocked] })

        await served.daemon.end()
    }
}
