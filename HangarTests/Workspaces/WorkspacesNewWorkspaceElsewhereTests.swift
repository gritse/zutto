//
//  WorkspacesNewWorkspaceElsewhereTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A new workspace that names no machine (⌘N) while a workspace of another machine is
/// selected: on that machine, whatever `workspace-inherit-working-directory` says, which
/// decides only the directory; greyed out while that machine takes none.
struct WorkspacesNewWorkspaceElsewhereTests {
    private typealias M = RemoteMacSamples

    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let off = Config(values: ["workspace-inherit-working-directory": ["false"]])

    // MARK: A Mac in the list

    @Test(arguments: [true, false])
    func aMacsAgentIsAskedForOne(following: Bool) throws {
        var state = try Self.macSelected()
        state.config = following ? Config() : Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let create = try #require(CatalogWindowSamples.sent(effects).last)

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(create.directory == (following ? "/Users/me/work" : nil))
        #expect(state.workspaces.filter { $0.machine == M.work.id }.count == 2)
        #expect(state.selectedWorkspace?.machine == M.work.id)
    }

    @Test func anEmptyWorkspaceOfAMacHasOneMadeThereAtHome() throws {
        var state = try Self.macSelected()
        let id = try #require(state.selection)
        state.workspaces[id: id]?.tabs = []
        state.workspaces[id: id]?.selectedTab = nil

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == nil)
    }

    @Test func whileTheMacsAgentIsNotReachedNewWorkspaceIsGreyedOut() throws {
        var state = try Self.macSelected()
        state.catalog.machines[M.mac]?.phase = .unreachable(.connectionEnded)

        let before = state.workspaces.map(\.id)
        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(!state.canAddWorkspace)
        #expect(AppCommand.newWorkspace.action(in: state) == nil)
        #expect(CatalogWindowSamples.sent(effects).isEmpty)
        #expect(state.workspaces.map(\.id) == before)
    }

    // MARK: A Linux machine

    @Test(arguments: [true, false])
    func aLinuxMachinesWorkspaceIsMadeThereAtHome(following: Bool) throws {
        var state = Self.linuxWindow()
        state.config = following ? Config() : Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let added = try #require(state.workspaces.last)

        #expect(effects == [.tabs(.startSession(tabID(added.id, 1), .relayed, on: .machine(Self.playground)))])
        #expect(added.machine == "Playground")
        #expect(added.tabs.first?.directory == nil)
        #expect(state.selection == added.id)
    }

    @Test func anEmptyLinuxWorkspaceHasOneMadeThere() {
        var state = Self.linuxWindow()
        state.workspaces[1].tabs = []
        state.workspaces[1].selectedTab = nil

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.last?.machine == "Playground")
    }

    @Test func onAMachineTheListDoesNotHaveNewWorkspaceIsGreyedOut() {
        var state = Self.linuxWindow()
        state.remotes.machines = []

        #expect(!state.canAddWorkspace)
        #expect(AppCommand.newWorkspace.action(in: state) == nil)

        expect(.addWorkspace, on: &state)
    }

    // MARK: Helpers

    /// This Mac's catalog and a Mac's, the Mac's workspace selected.
    private static func macSelected() throws -> WorkspacesState {
        var state = M.both()

        state.selection = try #require(M.macWorkspace(state)?.id)

        return state
    }

    /// Workspace 1 on this Mac, and 2, selected, on the playground, each with a tab.
    private static func linuxWindow() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")
        state.remotes.machines = [playground]

        return state
    }
}
