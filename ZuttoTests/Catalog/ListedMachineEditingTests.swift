//
//  ListedMachineEditingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What is asked of a Mac's agent, and nothing while it is not reached; a tab another
/// Zutto took, taken back with a button and by nothing else.
struct ListedMachineEditingTests {
    private typealias M = ListedMachineSamples

    // MARK: Edits

    @Test func renamingAMacsWorkspaceAsksItsAgent() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let rename = CatalogRequest.rename(id: 2, workspace: CatalogSamples.workspaceID, to: "Elsewhere")

        let effects = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))

        #expect(effects == [.catalog(.send(M.mac, rename))])
        #expect(M.macWorkspace(state)?.name == "Elsewhere")
        #expect(M.thisMacsWorkspace(state)?.name == "Work")
    }

    @Test func nothingOfAMacIsChangedOrClosedWhileItsAgentIsNotReached() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))

        state.catalog.machines[M.mac]?.phase = .unreachable(.connectionEnded)

        let before = state
        let renamed = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))
        let added = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(renamed.isEmpty)
        #expect(added.isEmpty)
        #expect(state.workspaces == before.workspaces)
    }

    @Test func aNewWorkspaceOnTheMacIsAskedOfItsAgent() {
        var state = M.both()

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))
        let sent = CatalogWindowSamples.sent(effects)

        let machines = effects.compactMap { effect -> CatalogMachine? in
            if case .catalog(.send(let machine, _)) = effect { machine } else { nil }
        }

        #expect(sent.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(machines == [M.mac, M.mac])
        #expect(state.workspaces.filter { $0.machine == "Work" }.count == 2)
    }

    // MARK: Take back

    @Test func aTabAnotherZuttoTookIsTakenBackWithTheButton() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))
        let takeBack = try #require(effects.firstIndex(of: .tabs(.takeBack(tab))))
        let attach = try #require(effects.firstIndex(of: .tabs(.attachSession(tab, socket: CatalogSamples.session.socket, on: M.work))))

        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(takeBack < attach)
        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.takesBack == false)
        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.phase == .rejoining)
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == nil)
    }

    /// The Mac's agent tells a status again only when it changes: Take Back keeps the
    /// one it told, so Claude Code's tab keeps its icon.
    @Test func aTabTakenBackKeepsWhatTheMacsAgentReported() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        let session = try #require(workspace.tabs[id: tab]?.relay?.session?.name)
        let working = CatalogEvent.status([session: [CatalogProgramStatus(id: "", state: "working", app: "claude-code")]])

        state.selection = workspace.id
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, working)))
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.phase == .rejoining)
        #expect(state.selectedWorkspace?.tabs[id: tab]?.status == ProgramStatus(program: "claude-code", activity: .working))
    }

    /// Decision 4: a taken tab is not taken back by being shown again.
    @Test func aTabAnotherZuttoTookIsNotTakenBackByItself() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))

        #expect(!effects.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)
    }

    /// Once no window shows the session, the other Zutto's went: the note goes, and
    /// the tab in front attaches as one that is not attached does. This Mac's tab of
    /// the same id is left alone.
    @Test func aTakenTabIsFreedOnceNoWindowShowsItsSession() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        let mine = try #require(M.thisMacsWorkspace(state))

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)
        state.workspaces[id: mine.id]?.tabs[0].relay?.phase = .lost(.replaced)

        let gone = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: ""])
        let effects = workspacesReduce(state: &state, action: .catalog(.told(M.mac, gone)))

        #expect(effects.contains(.tabs(.attachSession(tab, socket: CatalogSamples.session.socket, on: M.work))))
        #expect(!effects.contains(.tabs(.takeBack(tab))))
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == nil)
        #expect(M.thisMacsWorkspace(state)?.tabs[0].relay?.phase == .lost(.replaced))
    }

    /// A freed tab that is not in front waits, and attaches when it is shown.
    @Test func aFreedTabThatIsNotInFrontAttachesWhenShown() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = try #require(M.thisMacsWorkspace(state)).id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let snapshot = CatalogEvent.snapshot(CatalogSamples.catalog(revision: 3), windows: [CatalogSamples.sessionID: ""])
        let freed = workspacesReduce(state: &state, action: .catalog(.told(M.mac, snapshot)))

        #expect(!freed.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == .unattached)

        let shown = workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))

        #expect(shown.contains(.tabs(.attachSession(tab, socket: CatalogSamples.session.socket, on: M.work))))
    }

    /// Decision 4 holds while the other window is there, and for an older holder
    /// that never tells whether one is: the note stays.
    @Test func aTakenTabStaysTakenWhileAnotherWindowShowsIt() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let shown = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: "another Zutto"])
        let older = CatalogEvent.status([CatalogSamples.sessionID: []], titles: [CatalogSamples.sessionID: "vim"])

        for event in [shown, older, CatalogEvent.snapshot(CatalogSamples.catalog(revision: 3))] {
            let effects = workspacesReduce(state: &state, action: .catalog(.told(M.mac, event)))

            #expect(!effects.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
            #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)
        }
    }

    /// No window says nothing to a tab that is attached, attaching or waiting for its
    /// Mac: only a taken tab is freed.
    @Test(arguments: [TabRelayPhase.attached, .rejoining, .reconnecting(hasView: true)])
    func noWindowChangesNothingForATabThatWasNotTaken(phase: TabRelayPhase) throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = phase

        let gone = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: ""])
        let effects = workspacesReduce(state: &state, action: .catalog(.told(M.mac, gone)))

        #expect(effects.isEmpty)
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == phase)
    }

    /// Two taken tabs on two Macs, with the same session id: each is freed by what its
    /// own Mac's agent tells.
    @Test func takenTabsOfTwoMacsAreEachFreedByTheirOwnAgent() throws {
        var state = M.both()
        let theirs = try #require(M.macWorkspace(state))
        let mine = try #require(M.thisMacsWorkspace(state))
        let gone = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: ""])

        state.workspaces[id: theirs.id]?.tabs[0].relay?.phase = .lost(.replaced)
        state.workspaces[id: mine.id]?.tabs[0].relay?.phase = .lost(.replaced)

        workspacesReduce(state: &state, action: .catalog(.told(M.mac, gone)))

        #expect(M.macWorkspace(state)?.tabs[0].relay?.phase != .lost(.replaced))
        #expect(M.thisMacsWorkspace(state)?.tabs[0].relay?.phase == .lost(.replaced))

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, gone)))

        #expect(M.thisMacsWorkspace(state)?.tabs[0].relay?.phase != .lost(.replaced))
    }

    /// A tab waiting for its Mac does not take its session back from another Zutto
    /// that shows it now (decision 4): it says so, with Take Back, and does not attach
    /// when the Mac is reached. A window the agent names as this Zutto's is the tab's
    /// own, whose connection the holder had not seen go: the tab attaches again.
    @Test func tabWaitingForItsMacYieldsToAnotherZuttosWindow() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .reconnecting(hasView: true)

        let own = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: state.catalog.zutto])

        #expect(workspacesReduce(state: &state, action: .catalog(.told(M.mac, own))).isEmpty)
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == .reconnecting(hasView: true))

        var reached = state

        #expect(reached.attachReconnectingTabs(on: M.mac).contains { if case .tabs(.rejoinSession) = $0 { true } else { false } })

        let another = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: "another Zutto"])
        let effects = workspacesReduce(state: &state, action: .catalog(.told(M.mac, another)))

        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)

        #expect(state.attachReconnectingTabs(on: M.mac).isEmpty)

        // A wait for its attach that was due meanwhile leaves it as it is.
        let due = workspacesReduce(state: &state, action: .reattachDue(tab))

        #expect(!due.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)
    }

    /// A taken tab whose session ended is free: with no holder, nobody shows it. It
    /// says the session ended, and attaches to nothing.
    @Test func aTakenTabWhoseSessionEndedIsFree() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        var ended = CatalogSamples.session

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)
        ended.state = .ended

        let effects = workspacesReduce(state: &state, action: .catalog(.told(M.mac, .session(CatalogEvent.sessionEndedWord, ended, revision: 4))))

        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == nil)
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == .unattached)
        #expect(!effects.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
    }

    /// Reconnect on the header tries the agent and the tabs again, and leaves a tab
    /// another Zutto took alone: only its button takes it back.
    @Test func reconnectOnTheHeaderLeavesATakenTabAlone() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))

        #expect(effects == [.catalog(.disconnect(M.mac)), .catalog(.connect(M.mac))])
        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == tab)
    }
}
