//
//  DaemonNoticeTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the window knows of who starts the sessions on this Mac: the reducer that
/// keeps it, the handler that looks and reports, what the notice says, and that the
/// app that hosts the tests asks the system nothing.
@MainActor
struct DaemonNoticeTests {
    // MARK: The reducer

    @Test(arguments: [
        DaemonStanding.unknown, .daemon, .app(.noAnswer), .app(.otherBuild), .app(.failed(reason: "no")),
    ])
    func standingThatWasFoundOutReplacesTheOneBefore(found: DaemonStanding) {
        var standing = DaemonStanding.app(.noAnswer)

        #expect(daemonReduce(standing: &standing, action: .standingChanged(found)).isEmpty)
        #expect(standing == found)
    }

    // MARK: The handler

    @Test func handlerLooksThroughTheWatcher() {
        let watcher = FakeDaemonWatcher()
        let cleanup = FakeDaemonCleanup()
        let handler = DaemonHandler(watcher: watcher, cleanup: cleanup)

        handler.execute(.check)
        handler.execute(.check)

        #expect(watcher.calls == [.check, .check])
        #expect(cleanup.calls.isEmpty)
    }

    @Test func handlerHasTheOldCopiesCleanedUp() {
        let watcher = FakeDaemonWatcher()
        let cleanup = FakeDaemonCleanup()
        let handler = DaemonHandler(watcher: watcher, cleanup: cleanup)

        handler.execute(.cleanUp)

        #expect(cleanup.calls == [.start])
        #expect(watcher.calls.isEmpty)
    }

    @Test func handlerReportsWhatTheWatcherFindsAsActions() {
        let watcher = FakeDaemonWatcher()
        let handler = DaemonHandler(watcher: watcher, cleanup: FakeDaemonCleanup())
        var actions: [DaemonAction] = []

        handler.onAction = { actions.append($0) }
        watcher.standing = .app(.noAnswer)
        handler.execute(.check)

        // Also what is found out later, when nobody asked: a session was started.
        watcher.onStanding(.daemon)

        #expect(actions == [.standingChanged(.app(.noAnswer)), .standingChanged(.daemon)])
    }

    // MARK: The notice

    @Test func noticeSaysWhatIsTheMatterAndWhatItMeansForNewSessions() {
        #expect(DaemonNotice(trouble: .noAnswer).message.contains("(it does not answer)"))
        #expect(DaemonNotice(trouble: .otherBuild).message.contains("(another program answers in its place)"))
        #expect(DaemonNotice(trouble: .failed(reason: "launchctl bootstrap ended with status 5")).message.contains("(launchctl bootstrap ended with status 5)"))

        for trouble in [DaemonTrouble.noAnswer, .otherBuild, .failed(reason: "no")] {
            #expect(DaemonNotice(trouble: trouble).message.hasPrefix("Hangar Agent is not in use"))
            #expect(DaemonNotice(trouble: trouble).message.hasSuffix("Force Quit ends them."))
        }
    }

    // MARK: The app that hosts the tests

    /// A launch that hosts the unit tests starts no session, copies no agent,
    /// removes no copy and runs no `launchctl`: it is handed fakes.
    @Test func appThatHostsTheTestsIsHandedFakes() {
        let local = LocalSessionServices.make()
        let remote = AppDelegate.makeRemote()

        #expect(local.launcher is FakeSessionLauncher)
        #expect(local.daemon is FakeDaemonWatcher)
        #expect(local.cleanup is FakeDaemonCleanup)
        #expect(remote.launcher is FakeRemoteSessionLauncher)
        #expect(remote.connections is FakeRemoteConnections)
    }
}
