//
//  WorkspacesNewWorkspaceElsewhereTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A new workspace that names no machine (⌘N) while a workspace of another machine is
/// selected: asked of that machine's agent, whatever `workspace-inherit-working-directory`
/// says, which decides only the directory; greyed out while that machine takes none.
struct WorkspacesNewWorkspaceElsewhereTests {
    private typealias M = ListedMachineSamples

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

    // MARK: Helpers

    /// This Mac's catalog and a Mac's, the Mac's workspace selected.
    private static func macSelected() throws -> WorkspacesState {
        var state = M.both()

        state.selection = try #require(M.macWorkspace(state)?.id)

        return state
    }
}
