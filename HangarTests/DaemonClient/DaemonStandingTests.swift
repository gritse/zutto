//
//  DaemonStandingTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the window knows of whether the daemon that keeps this Mac's catalog can be
/// used: the reducer that keeps it, the handler that looks and reports, and that the
/// app that hosts the tests asks the system nothing.
@MainActor
struct DaemonStandingTests {
    // MARK: The reducer

    @Test(arguments: [
        DaemonStanding.unknown, .daemon, .unusable(.noAnswer), .unusable(.otherBuild), .unusable(.failed(reason: "no")),
    ])
    func standingThatWasFoundOutReplacesTheOneBefore(found: DaemonStanding) {
        var standing = DaemonStanding.unusable(.noAnswer)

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

        handler.execute(.cleanUp(keepsLoginJob: true))

        #expect(cleanup.calls == [.start(keepsLoginJob: true)])
        #expect(watcher.calls.isEmpty)
    }

    @Test func handlerReportsWhatTheWatcherFindsAsActions() {
        let watcher = FakeDaemonWatcher()
        let handler = DaemonHandler(watcher: watcher, cleanup: FakeDaemonCleanup())
        var actions: [DaemonAction] = []

        handler.onAction = { actions.append($0) }
        watcher.standing = .unusable(.noAnswer)
        handler.execute(.check)

        // Also what is found out later, when nobody asked.
        watcher.onStanding(.daemon)

        #expect(actions == [.standingChanged(.unusable(.noAnswer)), .standingChanged(.daemon)])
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
