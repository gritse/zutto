//
//  WorkspacesClaudeSkillTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The window's part of configuring Zutto through Claude Code: when the launch's offer
/// waits for another, and where the tab opens with its line.
struct WorkspacesClaudeSkillTests {
    private static let tab = ClaudeSkillTab(folder: "/Users/me/.config/zutto", line: "claude 'configure'")
    private static let playground = RemoteMachine.sample(name: "Playground")

    @Test func launchOfferWaitsForGhosttysOffer() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.ghosttyImport = .offered
        workspacesReduce(state: &state, action: .claudeSkill(.launchChecked(offerIsDue: true)))

        #expect(state.claudeSkill == .idle)
    }

    @Test func launchOfferWaitsForTheImportOffer() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.claudeImportOfferDue = true
        workspacesReduce(state: &state, action: .claudeSkill(.launchChecked(offerIsDue: true)))

        #expect(state.claudeSkill == .idle)
    }

    @Test func launchLooksAtTheSkillAfterGhostty() {
        var state = WorkspacesState()
        let effects = workspacesReduce(state: &state, action: .windowAppeared)
        let ghostty = effects.firstIndex(of: .ghosttyImport(.check))
        let skill = effects.firstIndex(of: .claudeSkill(.checkAtLaunch))

        #expect(ghostty != nil)
        #expect(skill.map { $0 > (ghostty ?? .max) } == true)
    }

    @Test func tabOpensInTheSelectedWorkspaceOnThisMacWithTheLine() throws {
        var state = WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1)], selection: 1, createdCount: 1)
        let effects = workspacesReduce(state: &state, action: .claudeSkill(.tabReady(Self.tab)))
        let workspace = try #require(state.workspaces[id: 1])
        let added = try #require(workspace.selectedTab)

        #expect(workspace.tabs.count == 2)
        #expect(added != tabID(1, 1))
        #expect(effects.contains(.tabs(.enterCommand(added, Self.tab.line))))
        #expect(workspace.tabs.last?.directory == Self.tab.folder)
    }

    @Test func remoteSelectionGetsANewWorkspaceOnThisMac() throws {
        var state = WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1, machine: "Playground")], selection: 1, createdCount: 1)

        state.remotes.machines = [Self.playground]

        let effects = workspacesReduce(state: &state, action: .claudeSkill(.tabReady(Self.tab)))
        let added = try #require(state.selectedWorkspace)
        let tab = try #require(added.selectedTab)

        #expect(added.id != 1)
        #expect(added.machine == nil)
        #expect(state.workspaces[id: 1]?.tabs.count == 1)
        #expect(effects.contains(.tabs(.enterCommand(tab, Self.tab.line))))
    }

    /// While this Mac's agent has not answered, its catalog takes no tab: the window
    /// says so rather than nothing.
    @Test func tabThatTheCatalogCannotTakeIsSaid() {
        var state = CatalogWindowSamples.connected()
        let effects = workspacesReduce(state: &state, action: .claudeSkill(.tabReady(Self.tab)))

        #expect(effects.isEmpty)
        #expect(state.claudeSkill == .tabNotOpened)

        workspacesReduce(state: &state, action: .claudeSkill(.failureDismissed))

        #expect(state.claudeSkill == .idle)
    }

    /// In this Mac's catalog the line waits for the tab's holder to listen.
    @Test func catalogTabEntersTheLineOnceAttached() throws {
        var state = CatalogWindowSamples.mirrored()
        let asked = workspacesReduce(state: &state, action: .claudeSkill(.tabReady(Self.tab)))
        let requests = CatalogWindowSamples.sent(asked)
        let session = try #require(requests.last?.session)

        #expect(requests.map(\.ask) == [CatalogRequest.createWord])
        #expect(state.catalog.machines[.thisMac]?.lines == [session: Self.tab.line])
        #expect(!asked.contains { if case .tabs(.enterCommand) = $0 { true } else { false } })

        var shown = try #require(state.catalog.machines[.thisMac]?.view)

        shown.revision += 1
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(shown))))

        let tab = try #require(state.workspaces.flatMap(\.tabs).first { $0.relay?.session?.name == session }?.id)
        let attached = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: requests[0].id, revision: shown.revision))))

        #expect(attached.contains(.tabs(.enterCommand(tab, Self.tab.line))))
        #expect(state.catalog.machines[.thisMac]?.lines.isEmpty == true)
    }
}
