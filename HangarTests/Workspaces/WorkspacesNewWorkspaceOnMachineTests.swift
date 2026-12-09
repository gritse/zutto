//
//  WorkspacesNewWorkspaceOnMachineTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A new workspace made on a machine's header (or in New Workspace On): with
/// `workspace-inherit-working-directory`, in the directory of the selected tab when
/// that is on the machine, and otherwise of the machine's tab selected most recently,
/// or, with none selected yet in this run, of its first workspace with a tab; at home
/// without one, without the setting, and always on a Linux machine.
struct WorkspacesNewWorkspaceOnMachineTests {
    private typealias M = RemoteMacSamples

    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let off = Config(values: ["workspace-inherit-working-directory": ["false"]])

    // MARK: This Mac, the old view

    @Test func theSelectedTabOfThisMacIsLookedUp() {
        var state = Self.oldViewWindow(selecting: [1])

        expect(.machine(.thisMac, .newWorkspace), on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    /// Workspace 1 was selected after 3, then the playground's.
    @Test func withAnotherMachineSelectedThisMacsMostRecentTabIsLookedUp() {
        var state = Self.oldViewWindow(selecting: [3, 1, 2])

        expect(.machine(.thisMac, .newWorkspace), on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    /// After a launch, which keeps no history.
    @Test func withNoWorkspaceOfThisMacSelectedYetItsFirstWithATabIsLookedUp() {
        var state = Self.oldViewWindow(selecting: [2])

        expect(.machine(.thisMac, .newWorkspace), on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    /// Workspace 3, selected last and in this Mac's section, has no tab left.
    @Test func aRecentWorkspaceWithoutATabIsPassedOver() {
        var state = Self.oldViewWindow(selecting: [1, 3])
        state.workspaces[2].tabs = []
        state.workspaces[2].selectedTab = nil

        expect(.machine(.thisMac, .newWorkspace), on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    /// Workspace 4 was selected after 3 and is gone: 3's tab, not the first one's.
    @Test func aRecentWorkspaceThatClosedIsPassedOver() {
        var state = Self.oldViewWindow(selecting: [])
        state.workspaces.append(.sample(id: 4, tabs: [1], selected: 1))

        for id in [3, 4, 2] {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }

        state.workspaces.removeAll { $0.id == 4 }

        expect(.machine(.thisMac, .newWorkspace), on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(3, 1))])
    }

    @Test func withNoWorkspaceOfThisMacWithATabItStartsAtHome() {
        var state = Self.oldViewWindow(selecting: [2])
        state.workspaces.removeAll { $0.machine == nil }

        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))
        let added = state.workspaces.last

        #expect(effects == [.tabs(.startSession(tabID(4, 1), .direct))])
        #expect(added?.machine == nil)
        #expect(added?.tabs.first?.directory == nil)
    }

    @Test func withTheSettingOffItStartsAtHome() {
        var state = Self.oldViewWindow(selecting: [1])
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))

        #expect(effects == [.tabs(.startSession(tabID(4, 1), .direct))])
        #expect(state.workspaces.last?.tabs.first?.directory == nil)
    }

    // MARK: A Linux machine

    @Test(arguments: [[2], [2, 1]])
    func aLinuxMachinesWorkspaceStartsAtHomeThere(selecting: [Workspace.ID]) throws {
        var state = Self.oldViewWindow(selecting: selecting)

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Playground"), .newWorkspace))
        let added = try #require(state.workspaces.last)

        #expect(effects == [.tabs(.startSession(tabID(added.id, 1), .relayed, on: .machine(Self.playground)))])
        #expect(added.machine == "Playground")
        #expect(added.tabs.first?.directory == nil)
    }

    // MARK: Catalogs, this Mac's and a Mac's

    @Test func thisMacsCatalogTakesTheSelectedTabsDirectory() throws {
        var state = try Self.catalogs(selecting: [.mac, .thisMac])

        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [.thisMac, .thisMac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == "/Users/me/here")
    }

    @Test func withTheMacSelectedThisMacsCatalogTakesItsMostRecentTabsDirectory() throws {
        var state = try Self.catalogs(selecting: [.thisMac, .mac])

        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [.thisMac, .thisMac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == "/Users/me/here")
    }

    @Test func aMacTakesTheSelectedTabsDirectory() throws {
        var state = try Self.catalogs(selecting: [.thisMac, .mac])

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == "/Users/me/work")
    }

    @Test func withThisMacSelectedAMacTakesItsMostRecentTabsDirectory() throws {
        var state = try Self.catalogs(selecting: [.mac, .thisMac])

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == "/Users/me/work")
        #expect(state.workspaces.filter { $0.machine == M.work.id }.count == 2)
    }

    /// After a launch, which keeps no history.
    @Test func aMacWithNoWorkspaceSelectedYetTakesItsFirstWithATab() throws {
        var state = try Self.catalogs(selecting: [.thisMac])

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == "/Users/me/work")
    }

    /// The Mac's one workspace, selected, has no tab.
    @Test func aMacWhoseWorkspaceHasNoTabStartsAtHome() throws {
        var state = try Self.catalogs(selecting: [.thisMac, .mac])
        let id = try #require(state.selection)
        state.workspaces[id: id]?.tabs = []
        state.workspaces[id: id]?.selectedTab = nil

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(WorkspacesNewWorkspaceTests.machines(effects) == [M.mac, M.mac])
        #expect(CatalogWindowSamples.sent(effects).last?.directory == nil)
    }

    @Test(arguments: [SidebarSection.ID.thisMac, .machine("Work")])
    func withTheSettingOffACatalogsStartsAtHome(section: SidebarSection.ID) throws {
        var state = try Self.catalogs(selecting: [.thisMac, .mac])
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .machine(section, .newWorkspace))

        #expect(CatalogWindowSamples.sent(effects).last?.directory == nil)
    }

    // MARK: Helpers

    private enum Side {
        case thisMac, mac
    }

    /// Workspaces 1 and 3 on this Mac, in the old view, and 2 on the playground, each
    /// with a tab, selected one after another in the order given.
    private static func oldViewWindow(selecting order: [Workspace.ID]) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: nil)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")
        state.workspaces[2] = .sample(id: 3, tabs: [1], selected: 1)
        state.remotes.machines = [playground]

        for id in order {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }

        return state
    }

    /// This Mac's catalog, its tab in `/Users/me/here`, and the Mac's, in
    /// `/Users/me/work`, their workspaces selected one after another in the order given.
    private static func catalogs(selecting order: [Side]) throws -> WorkspacesState {
        var state = M.both()
        let thisMac = try #require(M.thisMacsWorkspace(state))
        let mac = try #require(M.macWorkspace(state))
        let tab = try #require(thisMac.selectedTab)

        state.workspaces[id: thisMac.id]?.tabs[id: tab]?.directory = "/Users/me/here"
        state.selection = nil
        state.recentWorkspaces = RecentSelections()

        for side in order {
            workspacesReduce(state: &state, action: .selectWorkspace(side == .thisMac ? thisMac.id : mac.id))
        }

        return state
    }
}
