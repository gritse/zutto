//
//  WorkspacesNewWorkspaceTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A new workspace that names no machine (⌘N) while a workspace of this Mac, or none,
/// is selected: on this Mac, in the selected tab's directory with
/// `workspace-inherit-working-directory`, at home without it.
struct WorkspacesNewWorkspaceTests {
    private typealias M = ListedMachineSamples

    private static let off = Config(values: ["workspace-inherit-working-directory": ["false"]])

    // MARK: The old view

    @Test func theSelectedTabsDirectoryIsLookedUpFirst() {
        var state = Self.oldViewWindow()

        expect(.addWorkspace, on: &state, effects: [.checkDirectoryForNewWorkspace(tabID(1, 1))])
    }

    @Test func theNewWorkspaceStartsInTheDirectoryLookedUp() {
        var state = Self.oldViewWindow()

        let effects = workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked("/tmp", of: tabID(1, 1)))

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
        #expect(state.selection == 2)
        #expect(state.workspaces.last?.machine == nil)
        #expect(state.workspaces.last?.tabs.first?.directory == "/tmp")
    }

    /// A shell just started cannot say where it is yet: ⌘N again at once.
    @Test func aShellThatCannotSayLeavesTheDirectoryTheTabIsKnownToBeIn() {
        var state = Self.oldViewWindow()
        state.workspaces[0].tabs[0].directory = "/srv"

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))

        #expect(state.workspaces.last?.tabs.first?.directory == "/srv")
    }

    @Test func withTheSettingOffTheOldViewsWorkspaceStartsAtHome() {
        var state = Self.oldViewWindow()
        state.config = Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
        #expect(state.workspaces.last?.tabs.first?.directory == nil)
    }

    @Test func withNoSelectionItIsMadeOnThisMacAtHome() {
        var state = Self.oldViewWindow()
        state.selection = nil

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
        #expect(state.workspaces.last?.machine == nil)
        #expect(state.workspaces.last?.tabs.first?.directory == nil)
    }

    // MARK: This Mac's catalog

    @Test(arguments: [true, false])
    func thisMacsCatalogIsAskedForOneInTheTabsDirectory(following: Bool) throws {
        var state = try Self.thisMacsCatalogSelected()
        state.config = following ? Config() : Self.off

        let effects = workspacesReduce(state: &state, action: .addWorkspace)
        let create = try #require(CatalogWindowSamples.sent(effects).last)

        #expect(Self.machines(effects) == [.thisMac, .thisMac])
        #expect(create.directory == (following ? "/Users/me/work" : nil))
        #expect(state.workspaces.filter { $0.machine == nil }.count == 2)
    }

    @Test func aTabWhoseDirectoryTheAgentDidNotTellStartsOneAtHome() throws {
        var state = try Self.thisMacsCatalogSelected()
        let tab = try #require(state.selectedWorkspace?.selectedTab)
        state.workspaces[id: tab.workspace]?.tabs[id: tab]?.directory = nil

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(CatalogWindowSamples.sent(effects).last?.directory == nil)
        #expect(Self.machines(effects) == [.thisMac, .thisMac])
    }

    @Test func aDirectoryLongerThanTheAgentTakesIsLeftOut() throws {
        var state = try Self.thisMacsCatalogSelected()
        let tab = try #require(state.selectedWorkspace?.selectedTab)
        state.workspaces[id: tab.workspace]?.tabs[id: tab]?.directory = "/" + String(repeating: "x", count: CatalogLimits.directoryBytes)

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(CatalogWindowSamples.sent(effects).last?.directory == nil)
    }

    @Test func beforeThisMacsAgentAnsweredNewWorkspaceIsGreyedOut() throws {
        var state = try Self.thisMacsCatalogSelected()
        state.catalog.machines[.thisMac]?.phase = .connecting

        let before = state.workspaces.map(\.id)
        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(!state.canAddWorkspace)
        #expect(AppCommand.newWorkspace.action(in: state) == nil)
        #expect(CatalogWindowSamples.sent(effects).isEmpty)
        #expect(state.workspaces.map(\.id) == before)
    }

    // MARK: Helpers

    /// Workspace 1 on this Mac, in the old view, with its tab selected.
    private static func oldViewWindow() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

        return state
    }

    /// This Mac's catalog and a Mac's, this Mac's workspace selected.
    private static func thisMacsCatalogSelected() throws -> WorkspacesState {
        var state = M.both()

        state.selection = try #require(M.thisMacsWorkspace(state)?.id)

        return state
    }

    /// The machines the effects ask something of.
    static func machines(_ effects: [WorkspacesEffect]) -> [CatalogMachine] {
        effects.compactMap { effect in
            if case .catalog(.send(let machine, _)) = effect { machine } else { nil }
        }
    }
}
