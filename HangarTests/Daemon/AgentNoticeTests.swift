//
//  AgentNoticeTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the window knows of who starts the sessions on this Mac: the reducer that
/// keeps it, the handler that looks and reports, what the notice says, and that the
/// app that hosts the tests asks the system nothing.
@MainActor
struct AgentNoticeTests {
    // MARK: The reducer

    @Test(arguments: [
        AgentStanding.unknown, .daemon, .app(.needsApproval), .app(.noAnswer), .app(.otherCopy), .app(.failed(reason: "no")),
    ])
    func standingThatWasFoundOutReplacesTheOneBefore(found: AgentStanding) {
        var standing = AgentStanding.app(.noAnswer)

        #expect(agentReduce(standing: &standing, action: .standingChanged(found)).isEmpty)
        #expect(standing == found)
    }

    @Test func askingForTheSettingsOpensThemAndLeavesTheStanding() {
        var standing = AgentStanding.app(.needsApproval)

        #expect(agentReduce(standing: &standing, action: .settingsRequested) == [.openSettings])
        #expect(standing == .app(.needsApproval))
    }

    // MARK: The handler

    @Test func handlerLooksAndOpensTheSettingsThroughTheWatcher() {
        let watcher = FakeAgentWatcher()
        let handler = AgentHandler(watcher: watcher)

        handler.execute(.check)
        handler.execute(.openSettings)
        handler.execute(.check)

        #expect(watcher.calls == [.check, .openSettings, .check])
    }

    @Test func handlerReportsWhatTheWatcherFindsAsActions() {
        let watcher = FakeAgentWatcher()
        let handler = AgentHandler(watcher: watcher)
        var actions: [AgentAction] = []

        handler.onAction = { actions.append($0) }
        watcher.standing = .app(.needsApproval)
        handler.execute(.check)

        // Also what is found out later, when nobody asked: a session was started.
        watcher.onStanding(.daemon)

        #expect(actions == [.standingChanged(.app(.needsApproval)), .standingChanged(.daemon)])
    }

    // MARK: The notice

    @Test func onlyBackgroundActivityThatIsOffIsAboutThePersonsApproval() {
        #expect(AgentNotice(trouble: .needsApproval).isAboutApproval)
        #expect(!AgentNotice(trouble: .noAnswer).isAboutApproval)
        #expect(!AgentNotice(trouble: .otherCopy).isAboutApproval)
        #expect(!AgentNotice(trouble: .failed(reason: "no")).isAboutApproval)
    }

    @Test func noticeSaysWhatIsTheMatterAndWhatItMeansForNewSessions() {
        #expect(AgentNotice(trouble: .needsApproval).message.contains("Background activity is off for Hangar."))
        #expect(AgentNotice(trouble: .needsApproval).message.contains("Login Items & Extensions"))
        #expect(AgentNotice(trouble: .noAnswer).message.contains("(it does not answer)"))
        #expect(AgentNotice(trouble: .otherCopy).message.contains("(another copy of Hangar has it)"))
        #expect(AgentNotice(trouble: .failed(reason: "The signature is not valid.")).message.contains("The signature is not valid."))

        for trouble in [AgentTrouble.noAnswer, .otherCopy, .failed(reason: "no")] {
            #expect(AgentNotice(trouble: trouble).message.hasSuffix("Force Quit ends them."))
        }
    }

    // MARK: The app that hosts the tests

    /// A launch that hosts the unit tests starts no session and asks the system
    /// nothing about a launch agent: it is handed fakes.
    @Test func appThatHostsTheTestsIsHandedFakes() {
        let made = AppDelegate.makeRemote()

        #expect(made.local is FakeSessionLauncher)
        #expect(made.launcher is FakeRemoteSessionLauncher)
        #expect(made.connections is FakeRemoteConnections)
        #expect(made.agent is FakeAgentWatcher)
    }
}
