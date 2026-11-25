//
//  WorkspaceTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What a workspace derives from its own values.
struct WorkspaceTests {
    // MARK: windowTitle

    @Test func windowIsCalledAfterTheWorkspaceWhileTheSelectedTabHasNoName() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        #expect(workspace.windowTitle == "Workspace 1")
    }

    @Test func windowIsCalledAfterTheNameOfTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.name = "Build server"

        #expect(workspace.windowTitle == "Build server")
    }

    @Test func windowIsCalledAfterTheNameOfTheSelectedTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.name = "Build server"
        workspace.tabs[1].name = "Deploy"

        #expect(workspace.windowTitle == "Deploy")
    }

    @Test func nameOfATabThatIsNotSelectedDoesNotNameTheWindow() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[0].name = "Deploy"

        #expect(workspace.windowTitle == "Workspace 1")
    }

    @Test func terminalTitleOfTheSelectedTabDoesNotNameTheWindow() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].title = "vim"

        #expect(workspace.windowTitle == "Workspace 1")
    }

    @Test func windowIsCalledAfterTheWorkspaceWithoutTabs() {
        #expect(Workspace.sample().windowTitle == "Workspace 1")
    }
}
