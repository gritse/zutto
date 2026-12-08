//
//  WorkspacesNewWorkspaceTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A new workspace that names no machine (⌘N): with `workspace-inherit-working-directory`
/// on, on the selected tab's machine and in its directory; with it off, on this Mac, at
/// home, whatever is selected.
struct WorkspacesNewWorkspaceTests {
    private typealias M = RemoteMacSamples

    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let off = Config(values: ["workspace-inherit-working-directory": ["false"]])

    // MARK: The old view

    @Test func theSelectedTabsDirectoryIsLookedUpFirst() {
        var state = Self.oldViewWindow()

        expect(.addWorkspace, on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    @Test func theNewWorkspaceStartsInTheDirectoryLookedUp() {
        var state = Self.oldViewWindow()

        let effects = workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked("/tmp"))

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
        #expect(state.selection == 2)
        #expect(state.workspaces.last?.machine == nil)
        #expect(state.workspaces.last?.tabs.first?.directory == "/tmp")
    }

    @Test func withTheSettingOffTheOldViewsWorkspaceStartsAtHome() {
        var state = Self.oldViewWindow()
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
        #expect(state.selection == 2)
        #expect(state.workspaces.last?.tabs.first?.directory == nil)
    }

    // MARK: This Mac's catalog

    @Test(arguments: [true, false])
    func thisMacsCatalogIsAskedForOneInTheTabsDirectory(following: Bool) throws {
        var state = M.both()
        state.selection = try #require(M.thisMacsWorkspace(state)?.id)
        state.config = following ? Config() : Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let create = try #require(CatalogWindowSamples.sent(effects).last)

        #expect(Self.machines(effects) == [.thisMac, .thisMac])
        #expect(create.directory == (following ? "/Users/me/work" : nil))
        #expect(state.workspaces.filter { $0.machine == nil }.count == 2)
    }

    // MARK: A Mac in the list

    @Test func aMacsAgentIsAskedForOneInTheTabsDirectory() throws {
        var state = M.both()
        state.selection = try #require(M.macWorkspace(state)?.id)

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let create = try #require(CatalogWindowSamples.sent(effects).last)

        #expect(Self.machines(effects) == [M.mac, M.mac])
        #expect(create.directory == "/Users/me/work")
        #expect(state.workspaces.filter { $0.machine == M.work.id }.count == 2)
        #expect(state.selectedWorkspace?.machine == M.work.id)
    }

    @Test func nothingIsMadeWhileTheMacsAgentIsNotReached() throws {
        var state = M.both()
        state.selection = try #require(M.macWorkspace(state)?.id)
        state.catalog.machines[M.mac]?.phase = .unreachable(.connectionEnded)

        let before = state.workspaces.map(\.id)
        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(CatalogWindowSamples.sent(effects).isEmpty)
        #expect(state.workspaces.map(\.id) == before)
        #expect(state.selection == M.macWorkspace(state)?.id)
    }

    @Test func withTheSettingOffAMacsWorkspaceIsNotFollowed() throws {
        var state = M.both()
        state.selection = try #require(M.macWorkspace(state)?.id)
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let create = try #require(CatalogWindowSamples.sent(effects).last)

        #expect(Self.machines(effects) == [.thisMac, .thisMac])
        #expect(create.directory == nil)
        #expect(state.workspaces.filter { $0.machine == M.work.id }.count == 1)
    }

    // MARK: A Linux machine

    @Test func aLinuxMachinesWorkspaceIsMadeThereAtHome() throws {
        var state = Self.linuxWindow()

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let added = try #require(state.workspaces.last)

        #expect(effects == [.tabs(.startSession(tabID(added.id, 1), .relayed, on: .machine(Self.playground)))])
        #expect(added.machine == "Playground")
        #expect(added.tabs.first?.directory == nil)
        #expect(state.selection == added.id)
    }

    @Test func withTheSettingOffALinuxMachinesWorkspaceIsNotFollowed() throws {
        var state = Self.linuxWindow()
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let added = try #require(state.workspaces.last)

        #expect(effects == [.tabs(.startSession(tabID(added.id, 1), .direct))])
        #expect(added.machine == nil)
    }

    @Test func nothingIsMadeOnAMachineThatIsSwitchedOff() {
        var state = Self.linuxWindow()
        state.remotes.machines = [.sample(name: "Playground", isEnabled: false)]

        expect(.addWorkspace, on: &state)
    }

    // MARK: Helpers

    /// Workspace 1 on this Mac, in the old view, with its tab selected.
    private static func oldViewWindow() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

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

    /// The machines the effects ask something of.
    private static func machines(_ effects: [WorkspacesEffect]) -> [CatalogMachine] {
        effects.compactMap { effect in
            if case .catalog(.send(let machine, _)) = effect { machine } else { nil }
        }
    }
}
