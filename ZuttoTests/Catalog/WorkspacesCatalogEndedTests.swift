//
//  WorkspacesCatalogEndedTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog's tabs whose sessions ended: the window starts none by itself, says why
/// with Start Again, takes a session back once anyone started it again, and tells
/// this Mac's agent the resume setting.
struct WorkspacesCatalogEndedTests {
    private static let session = CatalogWindowSamples.session

    /// The window starts no ended session by itself, also not the one in front: its
    /// agent starts again what was lost while it did not run, and the tab says why
    /// it ended.
    @Test(arguments: [CatalogEndReason.lost, .exited, .asked])
    func anEndedSessionInFrontIsNotStartedAgainByTheWindow(reason: CatalogEndReason) {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended
        catalog.sessions[0].endReason = reason

        var state = CatalogWindowSamples.connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))

        #expect(!CatalogWindowSamples.sent(effects).contains { $0.ask == CatalogRequest.restartWord })
        #expect(!effects.contains { if case .tabs(.rejoinSession) = $0 { true } else { false } })
        #expect(state.workspaces[0].tabs[0].relay?.phase == .unattached)
        #expect(state.focusedTab.flatMap(state.endedTab(for:)) == EndedTab(tab: tabID(1, 1), reason: reason))
    }

    /// The session the agent starts again is attached once it is told restarted,
    /// which it is once its holder listens.
    @Test func aSessionTheAgentStartsAgainIsAttachedOnceItIsToldRestarted() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended
        catalog.sessions[0].endReason = .lost

        var state = CatalogWindowSamples.mirrored(catalog)
        var restarted = catalog.sessions[0]

        restarted.state = .running
        restarted.endReason = nil

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .session(CatalogEvent.sessionRestartedWord, restarted, revision: 4))))

        #expect(effects.contains(.tabs(.rejoinSession(tabID(1, 1), Self.session, on: .thisMac))))
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
        #expect(state.focusedTab.flatMap(state.endedTab(for:)) == nil)
    }

    /// Start Again has the agent start the session again, and the tab attaches once
    /// it answers that its holder listens. The request carries no `resume`: the
    /// agent goes by the settings of the Zutto on its Mac.
    @Test func startAgainRestartsAnEndedSessionAndAttachesOnceItsHolderListens() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended
        catalog.sessions[0].endReason = .exited

        var state = CatalogWindowSamples.mirrored(catalog)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .startAgain), in: 1))

        #expect(CatalogWindowSamples.sent(effects) == [.restart(id: 2, session: CatalogSamples.sessionID)])
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
        #expect(state.focusedTab.flatMap(state.endedTab(for:)) == nil)

        let attached = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        #expect(attached.contains(.tabs(.rejoinSession(tabID(1, 1), Self.session, on: .thisMac))))
    }

    /// Start Again on a tab whose session runs asks nothing.
    @Test func startAgainOnASessionThatRunsAsksNothing() {
        var state = CatalogWindowSamples.mirrored()
        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .startAgain), in: 1))

        #expect(CatalogWindowSamples.sent(effects).isEmpty)
    }

    /// A restart the agent refuses leaves the tab saying it has no session, and it is
    /// not asked again by itself.
    @Test func aRefusedStartLosesTheTab() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended

        var state = CatalogWindowSamples.mirrored(catalog)

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .startAgain), in: 1))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: 2, "no room"))))

        #expect(state.workspaces[0].tabs[0].relay?.phase == .lost(.unreachable))
        #expect(!effects.contains { if case .catalog(.send(_, let request)) = $0 { request.ask == CatalogRequest.restartWord } else { false } })
        #expect(state.focusedTab.flatMap(state.endedTab(for:))?.startFailed == true)
        #expect(state.focusedTab.flatMap(state.endedTab(for:))?.text.hasSuffix("Starting it again failed.") == true)
    }

    /// While the agent is not reached, Start Again waits, and says so.
    @Test func startAgainWaitsForAnAgentThatAnswers() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended

        var state = CatalogWindowSamples.mirrored(catalog)

        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .connectionEnded)))

        #expect(state.focusedTab.flatMap(state.endedTab(for:))?.canStartAgain == false)
        #expect(state.focusedTab.flatMap(state.endedTab(for:))?.waitText != nil)
        #expect(CatalogWindowSamples.sent(workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .startAgain), in: 1))).isEmpty)
    }

    /// A tab that lost its session takes it again once someone else started it
    /// again: put back to wait, and attached as the tab in front. One another
    /// Zutto took stays as it is.
    @Test(arguments: [SessionLoss.sessionEnded, .replaced])
    func aTabThatLostItsSessionTakesItAgainOnceItIsRestarted(loss: SessionLoss) {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended
        catalog.sessions[0].endReason = .lost

        var state = CatalogWindowSamples.mirrored(catalog)
        var restarted = catalog.sessions[0]

        state.workspaces[0].tabs[0].relay?.phase = .lost(loss)
        restarted.state = .running
        restarted.endReason = nil

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .session(CatalogEvent.sessionRestartedWord, restarted, revision: 4))))

        if loss == .replaced {
            #expect(state.workspaces[0].tabs[0].relay?.phase == .lost(.replaced))
            #expect(!effects.contains(.tabs(.letGoOfSession(tabID(1, 1)))))
        } else {
            #expect(effects.prefix(1) == [.tabs(.letGoOfSession(tabID(1, 1)))])
            #expect(effects.contains(.tabs(.rejoinSession(tabID(1, 1), Self.session, on: .thisMac))))
            #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
        }
    }

    /// This Mac's agent is told the setting for what it starts again by itself, at
    /// every connection and when the config changes it; another Mac's is not.
    @Test func thisMacsAgentIsToldTheResumeSetting() {
        var state = CatalogWindowSamples.connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let ready = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(ready).contains(.settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, shellIntegration: "detect", restorePrograms: []))))

        let off = Config(values: ["tab-restore-claude-code-session": ["false"]])
        let changed = workspacesReduce(state: &state, action: .config(.loaded(off)))

        #expect(CatalogWindowSamples.sent(changed) == [.settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: false, shellIntegration: "detect", restorePrograms: []))])

        let same = workspacesReduce(state: &state, action: .config(.loaded(off)))

        #expect(CatalogWindowSamples.sent(same).isEmpty)
    }

    /// This Mac's agent starts every shell of this Mac's tabs, so it is told whether
    /// they read the script that names their tabs, at every connection, as above, and
    /// when the config changes it, once.
    @Test func thisMacsAgentIsToldHowItsShellsStart() {
        var state = CatalogWindowSamples.connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))))
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))

        let none = Config(values: ["shell-integration": ["none"]])
        let changed = workspacesReduce(state: &state, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(changed) == [.settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, shellIntegration: "none", restorePrograms: []))])

        let same = workspacesReduce(state: &state, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(same).isEmpty)

        // A value that is neither of the two is no value: the setting is on again.
        let named = workspacesReduce(state: &state, action: .config(.loaded(Config(values: ["shell-integration": ["zsh"]]))))

        #expect(CatalogWindowSamples.sent(named) == [.settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, shellIntegration: "detect", restorePrograms: []))])
    }
}
