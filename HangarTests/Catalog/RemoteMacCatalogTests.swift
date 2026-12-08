//
//  RemoteMacCatalogTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A Mac in the list (`"kind": "mac"`) in the window: its catalog beside this Mac's,
/// with the same ids, as a clone of one disk has, kept apart; its standing in its
/// header; its edits asked of its agent, and none while it is not reached; a tab
/// another Hangar took, taken back with a button; and the list bringing it and
/// taking it away.
struct RemoteMacCatalogTests {
    private static let work = RemoteMachine.sampleMac()
    private static let mac = CatalogMachine.mac("Work")
    private static let seed = UUID(uuidString: "22222222-3333-4444-8555-666666666666") ?? UUID()

    /// This Mac's catalog and the Mac's, the same samples' catalog on both, mirrored
    /// and subscribed: this Mac's workspace is 1, the Mac's 2.
    private static func both() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [work]
        state.catalog.machines[mac] = MachineCatalog(subscription: 1, asked: 1, seed: seed, build: .tests)

        workspacesReduce(state: &state, action: .catalog(.told(mac, .snapshot(CatalogSamples.catalog(revision: 3)))))
        workspacesReduce(state: &state, action: .catalog(.replied(mac, .done(id: 1, revision: 3))))

        return state
    }

    private static func macWorkspace(_ state: WorkspacesState) -> Workspace? {
        state.workspaces.first { $0.machine == work.id }
    }

    private static func thisMacsWorkspace(_ state: WorkspacesState) -> Workspace? {
        state.workspaces.first { $0.machine == nil }
    }

    private static func section(_ state: WorkspacesState) -> SidebarSection? {
        state.sidebarSections.first { $0.id == .machine(work.id) }
    }

    // MARK: Two catalogs with the same ids

    @Test func twoCatalogsWithTheSameIDsAreTwoGroupsOfWorkspaces() throws {
        let state = Self.both()
        let mine = try #require(Self.thisMacsWorkspace(state))
        let theirs = try #require(Self.macWorkspace(state))

        #expect(state.workspaces.count == 2)
        #expect(mine.catalog == theirs.catalog)
        #expect(mine.tabs.map(\.relay?.session) == theirs.tabs.map(\.relay?.session))
        #expect(state.catalogMachine(of: mine) == .thisMac)
        #expect(state.catalogMachine(of: theirs) == Self.mac)
        #expect(Self.section(state)?.workspaces.map(\.id) == [theirs.id])
    }

    /// The Mac renames its session: this Mac's tab of the same id stays as it was,
    /// and so does this Mac's catalog.
    @Test func anEventOfTheMacChangesOnlyItsOwnWorkspaces() throws {
        var state = Self.both()
        var renamed = CatalogSamples.session

        renamed.name = "remote build"

        let thisMacsCatalog = state.catalog.machines[.thisMac]

        workspacesReduce(state: &state, action: .catalog(.told(Self.mac, .session(CatalogEvent.sessionChangedWord, renamed, revision: 4))))

        #expect(Self.macWorkspace(state)?.tabs.map(\.name) == ["remote build"])
        #expect(Self.thisMacsWorkspace(state)?.tabs.map(\.name) == ["build"])
        #expect(state.catalog.machines[.thisMac] == thisMacsCatalog)
    }

    /// A session started on the Mac attaches the Mac's tab, through the Mac, and no
    /// tab of this Mac's with the same session.
    @Test func aSessionStartedOnTheMacAttachesItsTabThere() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))

        state.selection = workspace.id

        let asked = workspacesReduce(state: &state, action: .tabs(.newTab, in: workspace.id))
        let create = try #require(CatalogWindowSamples.sent(asked).first)
        let tab = try #require(Self.macWorkspace(state)?.selectedTab)

        #expect(asked.contains(.catalog(.send(Self.mac, create))))

        // The agent tells the session before it answers.
        var catalog = CatalogSamples.catalog(revision: 3)
        let applied = catalog.apply(create, socketFolder: "/tmp")

        for event in applied.events {
            workspacesReduce(state: &state, action: .catalog(.told(Self.mac, event)))
        }

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(Self.mac, applied.reply)))
        let rejoined = effects.compactMap { effect -> SessionPlace? in
            if case .tabs(.rejoinSession(_, _, let place)) = effect { place } else { nil }
        }

        #expect(effects.contains { if case .tabs(.rejoinSession(tab, _, _)) = $0 { true } else { false } })
        #expect(rejoined == [.machine(Self.work)])
    }

    // MARK: Standing

    @Test func theHeaderSaysWhereTheWindowIsWithTheMacsAgent() {
        var state = Self.both()

        #expect(Self.section(state)?.status == .ready)
        #expect(Self.section(state)?.takesNewWorkspaces == true)

        state.catalog.machines[Self.mac]?.phase = .connecting

        #expect(Self.section(state)?.status == .connecting)
        #expect(Self.section(state)?.isConnecting == true)
        #expect(Self.section(state)?.warning == nil)
        #expect(Self.section(state)?.takesNewWorkspaces == false)

        for trouble in [CatalogTrouble.notReached("Connection refused"), .notInstalled, .agentNotRunning, .otherVersion, .handingOver] {
            state.catalog.machines[Self.mac]?.phase = .unreachable(trouble)

            #expect(Self.section(state)?.status == .agentUnreachable(trouble))
            #expect(Self.section(state)?.warning?.contains(trouble.reason) == true)
            #expect(Self.section(state)?.offersConnecting == true)
            #expect(Self.section(state)?.takesNewWorkspaces == false)
        }
    }

    @Test func aMacWhoseAgentIsNotReachedSaysSoInPlaceOfATabThatIsNotConnected() throws {
        var state = Self.both()

        state.selection = try #require(Self.macWorkspace(state)).id
        state.catalog.machines[Self.mac]?.phase = .unreachable(.agentNotRunning)

        #expect(state.selectedWorkspaceNote == .waiting(machine: "Work", .agentUnreachable(.agentNotRunning)))
    }

    @Test func reconnectOnTheHeaderTriesTheMacsAgentAgain() {
        var state = Self.both()

        state.catalog.machines[Self.mac]?.phase = .unreachable(.agentNotRunning)

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))

        #expect(effects == [.catalog(.connect(Self.mac))])
        #expect(state.catalog.machines[Self.mac]?.phase == .connecting)
    }

    // MARK: Edits

    @Test func renamingAMacsWorkspaceAsksItsAgent() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))
        let rename = CatalogRequest.rename(id: 2, workspace: CatalogSamples.workspaceID, to: "Elsewhere")

        let effects = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))

        #expect(effects == [.catalog(.send(Self.mac, rename))])
        #expect(Self.macWorkspace(state)?.name == "Elsewhere")
        #expect(Self.thisMacsWorkspace(state)?.name == "Work")
    }

    @Test func nothingOfAMacIsChangedOrClosedWhileItsAgentIsNotReached() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))

        state.catalog.machines[Self.mac]?.phase = .unreachable(.connectionEnded)

        let before = state
        let renamed = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))
        let added = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(renamed.isEmpty)
        #expect(added.isEmpty)
        #expect(state.workspaces == before.workspaces)
    }

    @Test func aNewWorkspaceOnTheMacIsAskedOfItsAgent() {
        var state = Self.both()

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))
        let sent = CatalogWindowSamples.sent(effects)

        let machines = effects.compactMap { effect -> CatalogMachine? in
            if case .catalog(.send(let machine, _)) = effect { machine } else { nil }
        }

        #expect(sent.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(machines == [Self.mac, Self.mac])
        #expect(state.workspaces.filter { $0.machine == "Work" }.count == 2)
    }

    // MARK: Take back

    @Test func aTabAnotherHangarTookIsTakenBackWithTheButton() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        let session = try #require(workspace.tabs.first?.relay?.session)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == tab)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.tabs(.rejoinSession(tab, session, on: .machine(Self.work)))))
        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.phase == .rejoining)
        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == nil)
    }

    /// Decision 4: a taken tab is not taken back by being shown again.
    @Test func aTabAnotherHangarTookIsNotTakenBackByItself() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))

        #expect(!effects.contains { if case .tabs(.rejoinSession) = $0 { true } else { false } })
        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == tab)
    }

    // MARK: The list

    @Test func aMacInTheListIsConnectedTo() {
        var state = CatalogWindowSamples.mirrored()

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [Self.work]))))

        #expect(effects.contains(.catalog(.connect(Self.mac))))
        #expect(state.catalog.machines[Self.mac] == MachineCatalog())
        #expect(Self.section(state)?.status == .connecting)
    }

    /// Switched off: its workspaces go with its catalog, how the window showed them
    /// is kept for when it is back, and the connection to its agent ends.
    @Test func aMacSwitchedOffTakesItsWorkspacesAway() throws {
        var state = Self.both()
        let workspace = try #require(Self.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(Self.macWorkspace(state) == nil)
        #expect(state.catalog.machines[Self.mac] == nil)
        #expect(state.catalog.machines[.thisMac] != nil)
        #expect(state.selection == Self.thisMacsWorkspace(state)?.id)
        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.catalog(.disconnect(Self.mac))))
        #expect(state.savedCatalogViews.map(\.machine) == ["Work"])
    }

    /// A machine that was listed as Linux before keeps its workspaces in the layout,
    /// set aside while it is a Mac.
    @Test func aMacsWorkspacesOfBeforeAreSetAsideWhenTheLayoutIsBroughtBack() {
        var state = WorkspacesState()
        let old = SavedWorkspace(id: 5, number: 1, machine: "Work")
        let linux = SavedWorkspace(id: 6, number: 2, machine: "Playground")

        state.remotes.machines = [Self.work, .sample()]

        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(version: 2, workspaces: [old, linux], createdCount: 6))))

        #expect(state.setAside == [old])
        #expect(state.workspaces.map(\.id) == [6])
        #expect(state.layout.workspaces.map(\.id) == [5, 6])
    }
}

/// What `catalogReduce` hands back names the machine the action was about, whose
/// sessions those it started or refused are.
struct CatalogChangesMachineTests {
    @Test func changesNameTheMachineOfTheAction() {
        var catalog = CatalogState()

        catalog.machines[.mac("Work")] = MachineCatalog(phase: .unreachable(.agentNotRunning))

        #expect(catalogReduce(catalog: &catalog, action: .retry(.mac("Work"))).machine == .mac("Work"))
        #expect(catalogReduce(catalog: &catalog, action: .reattachDue(WorkspaceTab.ID(workspace: 1, number: 1))).machine == nil)
    }
}
