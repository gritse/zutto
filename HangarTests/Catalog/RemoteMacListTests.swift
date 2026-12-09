//
//  RemoteMacListTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The list bringing a Mac and taking it away, a kind or a name that changes, and the
/// workspaces kept of a machine from before it was a Mac.
struct RemoteMacListTests {
    private typealias M = RemoteMacSamples

    // MARK: The list

    @Test func aMacInTheListIsConnectedTo() {
        var state = CatalogWindowSamples.mirrored()

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [M.work]))))

        #expect(effects.contains(.catalog(.connect(M.mac))))
        #expect(state.catalog.machines[M.mac] == MachineCatalog())
        #expect(M.section(state)?.status == .connecting)
    }

    /// Switched off: its workspaces go with its catalog, how the window showed them
    /// is kept for when it is back, and the connection to its agent ends.
    @Test func aMacSwitchedOffTakesItsWorkspacesAway() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(M.macWorkspace(state) == nil)
        #expect(state.catalog.machines[M.mac] == nil)
        #expect(state.catalog.machines[.thisMac] != nil)
        #expect(state.selection == M.thisMacsWorkspace(state)?.id)
        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.catalog(.disconnect(M.mac))))
        #expect(state.savedCatalogViews.map(\.machine) == ["Work"])
    }

    /// A machine that was listed as Linux before keeps its workspaces in the layout,
    /// set aside while it is a Mac.
    @Test func aMacsWorkspacesOfBeforeAreSetAsideWhenTheLayoutIsBroughtBack() {
        var state = WorkspacesState()
        let old = SavedWorkspace(id: 5, number: 1, machine: "Work")
        let linux = SavedWorkspace(id: 6, number: 2, machine: "Playground")

        state.remotes.machines = [M.work, .sample()]
        state.config = .inAppView

        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(version: 2, workspaces: [old, linux], createdCount: 6))))

        #expect(state.setAside == [old])
        #expect(state.workspaces.map(\.id) == [6])
        #expect(state.layout.workspaces.map(\.id) == [5, 6])
    }

    /// Linux, then a Mac, then Linux again, while the window is open: the Linux
    /// workspace is set aside while the machine is a Mac, comes back after, and the
    /// two never share a connection.
    @Test func aMachineWhoseKindChangesSetsAsideAndBringsBackItsWorkspaces() throws {
        var state = CatalogWindowSamples.mirrored()
        let linux = RemoteMachine.sample(name: "Work", destination: "work-mac")

        workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [linux]))))
        workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        let kept = try #require(state.workspaces.first { $0.machine == "Work" })
        let toMac = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [M.work]))))

        #expect(state.workspaces[id: kept.id] == nil)
        #expect(state.setAside.map(\.id) == [kept.id])
        #expect(toMac.contains(.remotes(.disconnect(linux))))
        #expect(toMac.contains(.catalog(.connect(M.mac))))
        #expect(SSHControlPath(for: linux) != SSHControlPath(for: M.work))

        let toLinux = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [linux]))))

        #expect(state.workspaces[id: kept.id]?.tabs.map(\.id) == kept.tabs.map(\.id))
        #expect(state.setAside.isEmpty)
        #expect(state.catalog.machines[M.mac] == nil)
        #expect(toLinux.contains(.catalog(.disconnect(M.mac))))
        #expect(toLinux.contains { effect in
            switch effect {
            case .tabs(.rejoinSession(_, _, .machine(linux))), .tabs(.startSession(_, _, .machine(linux))): true
            default: false
            }
        })
    }

    /// A Mac renamed in the list is another machine: the old name's catalog ends,
    /// its view kept under that name, and the new name's is connected to.
    @Test func aMacRenamedInTheListIsAnotherCatalog() {
        var state = M.both()
        let renamed = RemoteMachine.sampleMac(name: "Office")

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [renamed]))))

        #expect(effects.contains(.catalog(.disconnect(M.mac))))
        #expect(effects.contains(.catalog(.connect(.mac("Office")))))
        #expect(state.catalog.machines[M.mac] == nil)
        #expect(state.catalog.machines[.mac("Office")] == MachineCatalog())
        #expect(state.savedCatalogViews.map(\.machine) == ["Work"])
        #expect(!state.workspaces.contains { $0.machine == "Work" })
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
