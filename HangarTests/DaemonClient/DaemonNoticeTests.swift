//
//  DaemonNoticeTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// What the window knows of who starts the sessions on this Mac: the reducer that
/// keeps it, the handler that looks and reports, what the notice says, and that the
/// app that hosts the tests asks the system nothing.
@MainActor
struct DaemonNoticeTests {
    // MARK: The reducer

    @Test(arguments: [
        DaemonStanding.unknown, .daemon, .app(.needsApproval), .app(.noAnswer), .app(.otherBuild), .app(.otherCopy), .app(.failed(reason: "no")),
    ])
    func standingThatWasFoundOutReplacesTheOneBefore(found: DaemonStanding) {
        var standing = DaemonStanding.app(.noAnswer)

        #expect(daemonReduce(standing: &standing, action: .standingChanged(found)).isEmpty)
        #expect(standing == found)
    }

    @Test func askingForTheSettingsOpensThemAndLeavesTheStanding() {
        var standing = DaemonStanding.app(.needsApproval)

        #expect(daemonReduce(standing: &standing, action: .settingsRequested) == [.openSettings])
        #expect(standing == .app(.needsApproval))
    }

    // MARK: The handler

    @Test func handlerLooksAndOpensTheSettingsThroughTheWatcher() {
        let watcher = FakeDaemonWatcher()
        let handler = DaemonHandler(watcher: watcher)

        handler.execute(.check)
        handler.execute(.openSettings)
        handler.execute(.check)

        #expect(watcher.calls == [.check, .openSettings, .check])
    }

    @Test func handlerReportsWhatTheWatcherFindsAsActions() {
        let watcher = FakeDaemonWatcher()
        let handler = DaemonHandler(watcher: watcher)
        var actions: [DaemonAction] = []

        handler.onAction = { actions.append($0) }
        watcher.standing = .app(.needsApproval)
        handler.execute(.check)

        // Also what is found out later, when nobody asked: a session was started.
        watcher.onStanding(.daemon)

        #expect(actions == [.standingChanged(.app(.needsApproval)), .standingChanged(.daemon)])
    }

    // MARK: The notice

    @Test func onlyBackgroundActivityThatIsOffIsAboutThePersonsApproval() {
        #expect(DaemonNotice(trouble: .needsApproval).isAboutApproval)
        #expect(!DaemonNotice(trouble: .noAnswer).isAboutApproval)
        #expect(!DaemonNotice(trouble: .otherBuild).isAboutApproval)
        #expect(!DaemonNotice(trouble: .otherCopy).isAboutApproval)
        #expect(!DaemonNotice(trouble: .failed(reason: "no")).isAboutApproval)
    }

    @Test func noticeSaysWhatIsTheMatterAndWhatItMeansForNewSessions() {
        #expect(DaemonNotice(trouble: .needsApproval).message.contains("Background activity is off for Hangar."))
        #expect(DaemonNotice(trouble: .needsApproval).message.contains("Login Items & Extensions"))
        #expect(DaemonNotice(trouble: .noAnswer).message.contains("(it does not answer)"))
        #expect(DaemonNotice(trouble: .otherCopy).message.contains("(another copy of Hangar has it)"))
        #expect(DaemonNotice(trouble: .otherBuild).message.contains("(it is another build of Hangar, and did not start again)"))
        #expect(DaemonNotice(trouble: .failed(reason: "The signature is not valid.")).message.contains("The signature is not valid."))

        for trouble in [DaemonTrouble.noAnswer, .otherBuild, .otherCopy, .failed(reason: "no")] {
            #expect(DaemonNotice(trouble: trouble).message.hasSuffix("Force Quit ends them."))
        }
    }

    // MARK: The app that hosts the tests

    /// A launch that hosts the unit tests starts no session and asks the system
    /// nothing about a launch agent: it is handed fakes.
    @Test func appThatHostsTheTestsIsHandedFakes() {
        let local = AppDelegate.makeLocal()
        let remote = AppDelegate.makeRemote()

        #expect(local.launcher is FakeSessionLauncher)
        #expect(local.daemon is FakeDaemonWatcher)
        #expect(remote.launcher is FakeRemoteSessionLauncher)
        #expect(remote.connections is FakeRemoteConnections)
    }
}
