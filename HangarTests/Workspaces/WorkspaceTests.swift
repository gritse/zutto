//
//  WorkspaceTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// What a workspace derives from its own values.
struct WorkspaceTests {
    // MARK: isRunningClaudeCode

    @Test func workspaceRunsClaudeCodeWhenOneOfItsTabsDoes() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1, claudeCode: [3])

        #expect(workspace.isRunningClaudeCode)
    }

    @Test func workspaceWithoutClaudeCodeInAnyTabDoesNotRunIt() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        #expect(!workspace.isRunningClaudeCode)
    }

    // MARK: windowTitle, after the workspace

    @Test func windowIsCalledAfterTheWorkspace() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        #expect(workspace.windowTitle(.workspace, numbersTabs: true) == "Workspace 1")
    }

    @Test func windowIsCalledAfterTheNameOfTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.name = "Build server"

        #expect(workspace.windowTitle(.workspace, numbersTabs: true) == "Build server")
    }

    @Test func nameOfTheSelectedTabDoesNotNameAWindowCalledAfterItsWorkspace() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].name = "Deploy"

        #expect(workspace.windowTitle(.workspace, numbersTabs: true) == "Workspace 1")
    }

    // MARK: windowTitle, after the selected tab

    @Test func windowIsCalledAfterTheNameOfTheSelectedTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[1].name = "Deploy"
        workspace.tabs[1].title = "vim"

        #expect(workspace.windowTitle(.tab, numbersTabs: true) == "Deploy")
    }

    @Test func windowIsCalledAfterTheTerminalTitleOfATabWithoutAName() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[1].title = "vim"

        #expect(workspace.windowTitle(.tab, numbersTabs: true) == "vim")
    }

    @Test func windowIsCalledAfterThePositionOfATabWithNeitherNameNorTitle() {
        // The tab's place in the strip, not the number in its id.
        let workspace = Workspace.sample(tabs: [4, 7], selected: 7)

        #expect(workspace.windowTitle(.tab, numbersTabs: true) == "2")
    }

    @Test func windowIsCalledAfterTheDirectoryOfSuchATabWhenTabsAreNotNumbered() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].directory = "/tmp"

        #expect(workspace.windowTitle(.tab, numbersTabs: false) == "/tmp")
    }

    @Test func nameOfATabThatIsNotSelectedDoesNotNameTheWindow() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[0].name = "Deploy"

        #expect(workspace.windowTitle(.tab, numbersTabs: true) == "2")
    }

    @Test func windowIsCalledAfterTheWorkspaceWhileItHasNoTabs() {
        #expect(Workspace.sample().windowTitle(.tab, numbersTabs: true) == "Workspace 1")
    }
}
