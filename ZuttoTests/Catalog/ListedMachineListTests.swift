//
//  ListedMachineListTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The list bringing a Mac and taking it away, a kind or a name that changes, and the
/// workspaces kept of a machine from before it was a Mac.
struct ListedMachineListTests {
    private typealias M = ListedMachineSamples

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

    /// What waits to be logged in to is kept by the catalog's machine, and goes with
    /// that catalog. Zutto asks only this Mac's catalog for such a session, and that
    /// one never ends: the test puts one under a listed machine's by hand.
    @Test func aMacSwitchedOffTakesWhatWaitedToLogInAway() {
        var state = M.both()

        state.logIns[M.mac] = [CatalogSamples.sessionID: .sample(name: "Playground")]

        workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(state.logIns.isEmpty)
    }

    /// Every machine of the list is its agent's catalog: a workspace the layout kept
    /// of a machine, of either kind, is of a version before that, and is gone.
    @Test func workspacesOfMachinesTheLayoutKeptAreDroppedWhenItIsBroughtBack() {
        var state = WorkspacesState()
        let old = SavedWorkspace(id: 5, number: 1, machine: "Work")
        let linux = SavedWorkspace(id: 6, number: 2, machine: "Playground")

        state.remotes.machines = [M.work, .sample()]
        state.config = .inAppView

        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(version: 2, workspaces: [old, linux], createdCount: 6))))

        #expect(state.setAside.isEmpty)
        #expect(state.workspaces.allSatisfy { $0.machine == nil })
        #expect(state.layout.workspaces.allSatisfy { $0.machine == nil })
    }

    /// Linux, then a Mac, then Linux again: each kind is a catalog of its own, with a
    /// connection of its own, and the one before is let go of.
    @Test func aMachineWhoseKindChangesIsAnotherCatalog() {
        var state = CatalogWindowSamples.mirrored()
        let linux = RemoteMachine.sample(name: "Work", destination: "work-mac")

        let first = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [linux]))))

        #expect(first.contains(.catalog(.connect(M.mac))))

        let toMachine = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [M.work]))))

        #expect(toMachine.contains(.remotes(.disconnect(linux))))
        #expect(toMachine.contains(.catalog(.disconnect(M.mac))))
        #expect(toMachine.contains(.catalog(.connect(M.mac))))
        #expect(SSHControlPath(for: linux) != SSHControlPath(for: M.work))

        let toLinux = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [linux]))))

        #expect(toLinux.contains(.remotes(.disconnect(M.work))))
        #expect(toLinux.contains(.catalog(.connect(M.mac))))
    }

    /// A Mac renamed in the list is another machine: the old name's catalog ends,
    /// its view kept under that name, and the new name's is connected to.
    @Test func aMacRenamedInTheListIsAnotherCatalog() {
        var state = M.both()
        let renamed = RemoteMachine.sampleMac(name: "Office")

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [renamed]))))

        #expect(effects.contains(.catalog(.disconnect(M.mac))))
        #expect(effects.contains(.catalog(.connect(.machine("Office")))))
        #expect(state.catalog.machines[M.mac] == nil)
        #expect(state.catalog.machines[.machine("Office")] == MachineCatalog())
        #expect(state.savedCatalogViews.map(\.machine) == ["Work"])
        #expect(!state.workspaces.contains { $0.machine == "Work" })
    }
}

/// What `catalogReduce` hands back names the machine the action was about, whose
/// sessions those it started or refused are.
struct CatalogChangesMachineTests {
    @Test func changesNameTheMachineOfTheAction() {
        var catalog = CatalogState()

        catalog.machines[.machine("Work")] = MachineCatalog(phase: .unreachable(.agentNotRunning))

        #expect(catalogReduce(catalog: &catalog, action: .retry(.machine("Work"))).machine == .machine("Work"))
    }
}
