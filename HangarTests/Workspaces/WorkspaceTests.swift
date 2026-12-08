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

    // MARK: signal

    @Test(arguments: [
        ([TabSignal.idle, .finished], TabSignal.finished),
        ([.finished, .working], .working),
        ([.working, .failed], .failed),
        ([.failed, .needsInput], .needsInput),
        ([.needsInput, .idle, .finished, .working, .failed], .needsInput),
    ])
    func workspaceShowsTheMostUrgentSignalAmongItsTabs(signals: [TabSignal], expected: TabSignal) {
        let workspace = Workspace.sample(showing: signals)

        #expect(workspace.signal == expected)
    }

    @Test func workspaceWithoutAProgramThatReportsHasNoSignal() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        #expect(workspace.signal == nil)
    }

    // MARK: needsInputCount

    @Test func workspaceCountsItsTabsThatNeedThePerson() {
        let workspace = Workspace.sample(showing: [.needsInput, .working, .needsInput, .finished])

        #expect(workspace.needsInputCount == 2)
    }

    @Test func workspaceCountsASingleTabThatNeedsThePerson() {
        let workspace = Workspace.sample(showing: [.idle, .needsInput])

        #expect(workspace.needsInputCount == 1)
    }

    @Test func workspaceWithoutATabThatNeedsThePersonHasNoCount() {
        let workspace = Workspace.sample(showing: [.working, .finished, .failed, .idle])

        #expect(workspace.needsInputCount == nil)
    }

    // MARK: Icon

    @Test func workspaceHasTheTerminalIconUntilThePersonChoosesOne() {
        #expect(Workspace.sample(tabs: [1], selected: 1).iconKind == .symbol("terminal"))
    }

    @Test func workspaceWithTheDefaultIconShowsTheClaudeLogoWhileClaudeCodeRunsInIt() {
        #expect(Workspace.sample(tabs: [1, 2], selected: 1, claudeCode: [2]).iconKind == .claudeLogo)
    }

    @Test func chosenIconStaysWhileClaudeCodeRunsInTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, claudeCode: [2])

        workspace.icon = WorkspaceIconChoice(symbol: "hammer")

        #expect(workspace.iconKind == .symbol("hammer"))
    }

    @Test func colorAloneKeepsTheDefaultIconAndItsClaudeLogo() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.color = .green

        #expect(workspace.iconKind == .symbol("terminal"))

        workspace.tabs[0].status = .claudeCode()

        #expect(workspace.iconKind == .claudeLogo)
    }

    @Test func terminalChosenAsAnIconStaysATerminalWhileClaudeCodeRuns() {
        var workspace = Workspace.sample(tabs: [1], selected: 1, claudeCode: [1])

        workspace.icon = WorkspaceIconChoice(symbol: "terminal")

        #expect(workspace.iconKind == .symbol("terminal"))
    }

    // MARK: Name

    @Test func workspaceWithoutTabsIsCalledByItsNumber() {
        #expect(Workspace.sample(id: 3).automaticName(following: .tab) == "Workspace 3")
        #expect(Workspace.sample(id: 3).automaticName(following: .directory) == "Workspace 3")
        #expect(Workspace.sample(id: 3).displayName(following: .tab) == "Workspace 3")
    }

    @Test func workspaceIsCalledAfterTheNameOfItsFirstTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[0].title = "vim"
        workspace.tabs[1].name = "Logs"

        #expect(workspace.displayName(following: .tab) == "Deploy")
    }

    @Test func workspaceIsCalledAfterTheTerminalTitleOfAFirstTabWithoutAName() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].title = "vim"

        #expect(workspace.displayName(following: .tab) == "vim")
    }

    @Test func workspaceIsCalledAfterTheDirectoryOfAFirstTabWithNeitherNameNorTitle() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].directory = "/tmp/build"

        // The whole directory, as the tab strip shows it: never the tab's position.
        #expect(workspace.displayName(following: .tab) == "/tmp/build")
    }

    @Test func workspaceWhoseFirstTabHasNotBeenAskedYetIsCalledAfterTheHomeDirectory() {
        let workspace = Workspace.sample(tabs: [1], selected: 1)

        #expect(workspace.displayName(following: .tab) == "~")
        #expect(workspace.displayName(following: .directory) == "~")
    }

    @Test func workspaceThatFollowsTheDirectoryIsCalledAfterItsLastPart() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[0].title = "vim"
        workspace.tabs[0].directory = "/Users/me/MyProjects/hangar/Hangar/Tabs"

        #expect(workspace.displayName(following: .directory) == "Tabs")
    }

    @Test func workspaceThatFollowsTheDirectoryIsCalledTildeAtHome() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].directory = NSHomeDirectory()

        #expect(workspace.displayName(following: .directory) == "~")
    }

    @Test func nameThePersonGaveWinsOverTheFirstTab() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.name = "Build server"
        workspace.tabs[0].name = "Deploy"

        #expect(workspace.displayName(following: .tab) == "Build server")
        #expect(workspace.displayName(following: .directory) == "Build server")
        #expect(workspace.automaticName(following: .tab) == "Deploy")
    }

    @Test func onlyAnUnnamedWorkspaceThatShowsItsFirstTabsDirectoryIsCalledAfterAPath() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        #expect(workspace.isCalledAfterPath(following: .tab))
        #expect(!workspace.isCalledAfterPath(following: .directory))
        #expect(!Workspace.sample().isCalledAfterPath(following: .tab))

        workspace.tabs[0].title = "vim"

        #expect(!workspace.isCalledAfterPath(following: .tab))

        workspace.tabs[0].title = nil
        workspace.name = "Build server"

        #expect(!workspace.isCalledAfterPath(following: .tab))
    }

    // MARK: windowTitle, after the workspace

    @Test func windowIsCalledAfterTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[1].name = "Logs"

        // The workspace's name, which is its first tab's, not the selected tab's.
        #expect(workspace.windowTitle(.workspace, numbersTabs: true, workspaceTitle: .tab) == "Deploy")
    }

    @Test func windowIsCalledAfterTheNameOfTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.name = "Build server"

        #expect(workspace.windowTitle(.workspace, numbersTabs: true, workspaceTitle: .tab) == "Build server")
    }

    @Test func windowCalledAfterItsWorkspaceFollowsTheSettingForTheWorkspace() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[0].directory = "/tmp/build"

        #expect(workspace.windowTitle(.workspace, numbersTabs: true, workspaceTitle: .directory) == "build")
    }

    // MARK: windowTitle, after the selected tab

    @Test func windowIsCalledAfterTheNameOfTheSelectedTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[1].name = "Deploy"
        workspace.tabs[1].title = "vim"

        #expect(workspace.windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "Deploy")
    }

    @Test func windowIsCalledAfterTheTerminalTitleOfATabWithoutAName() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[1].title = "vim"

        #expect(workspace.windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "vim")
    }

    @Test func windowIsCalledAfterThePositionOfATabWithNeitherNameNorTitle() {
        // The tab's place in the strip, not the number in its id.
        let workspace = Workspace.sample(tabs: [4, 7], selected: 7)

        #expect(workspace.windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "2")
    }

    @Test func windowIsCalledAfterTheDirectoryOfSuchATabWhenTabsAreNotNumbered() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].directory = "/tmp"

        #expect(workspace.windowTitle(.tab, numbersTabs: false, workspaceTitle: .tab) == "/tmp")
    }

    @Test func nameOfATabThatIsNotSelectedDoesNotNameTheWindow() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

        workspace.tabs[0].name = "Deploy"

        #expect(workspace.windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "2")
    }

    @Test func windowIsCalledAfterTheWorkspaceWhileItHasNoTabs() {
        #expect(Workspace.sample().windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "Workspace 1")
    }

    // MARK: Closing the tabs around one

    @Test func otherTabsCanBeClosedWhenThereAreAny() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        #expect(workspace.canCloseTabs(otherThan: tabID(3)))
        #expect(!Workspace.sample(tabs: [1], selected: 1).canCloseTabs(otherThan: tabID(1)))
        #expect(!workspace.canCloseTabs(otherThan: tabID(9)))
    }

    @Test func tabsToTheRightCanBeClosedUnlessTheTabIsTheLast() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        #expect(workspace.canCloseTabs(after: tabID(1)))
        #expect(!workspace.canCloseTabs(after: tabID(3)))
        #expect(!workspace.canCloseTabs(after: tabID(9)))
    }

    @Test func commandsThatCloseTabsAroundTheSelectedOneGoByTheSelectedTab() {
        let middle = Workspace.sample(tabs: [1, 2, 3], selected: 2)
        let last = Workspace.sample(tabs: [1, 2, 3], selected: 3)
        let none = Workspace.sample(tabs: [1, 2, 3])

        #expect(middle.canCloseOtherTabs)
        #expect(middle.canCloseTabsToTheRight)
        #expect(last.canCloseOtherTabs)
        #expect(!last.canCloseTabsToTheRight)
        #expect(!none.canCloseOtherTabs)
        #expect(!none.canCloseTabsToTheRight)
    }

    // MARK: A workspace on another machine

    /// Where a shell is on another machine is not known here, and a path on this Mac
    /// would be wrong: a workspace there is called after its machine where one on this
    /// Mac is called after a directory, never `~`.
    @Test func workspaceOnAMachineIsCalledAfterTheMachineWhereAnotherIsCalledAfterADirectory() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, machine: "Playground")

        #expect(workspace.automaticName(following: .tab) == "Playground")
        #expect(workspace.automaticName(following: .directory) == "Playground")
        #expect(workspace.displayName(following: .tab) == "Playground")
        #expect(!workspace.isCalledAfterPath(following: .tab))

        // A directory a tab there should never hold changes nothing.
        workspace.tabs[0].directory = "/Users/me/Projects"

        #expect(workspace.automaticName(following: .tab) == "Playground")
        #expect(workspace.automaticName(following: .directory) == "Playground")
    }

    /// What its first tab shows still comes first, and the person's name before that.
    @Test func workspaceOnAMachineIsStillCalledAfterItsFirstTabsTitleAndItsOwnName() {
        var workspace = Workspace.sample(tabs: [1], selected: 1, machine: "Playground")

        workspace.tabs[0].title = "claude@playground: ~/work"

        #expect(workspace.automaticName(following: .tab) == "claude@playground: ~/work")
        #expect(workspace.automaticName(following: .directory) == "Playground")

        workspace.name = "Build server"

        #expect(workspace.displayName(following: .tab) == "Build server")
    }

    @Test func workspaceOnAMachineWithoutTabsIsCalledByItsNumber() {
        #expect(Workspace.sample(id: 3, machine: "Playground").automaticName(following: .tab) == "Workspace 3")
    }

    /// The window is called after the selected tab, which shows its position, or the
    /// machine where a tab on this Mac shows its directory.
    @Test func windowOfAWorkspaceOnAMachineIsNeverCalledAfterADirectoryOfThisMac() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2, machine: "Playground")

        #expect(workspace.windowTitle(.tab, numbersTabs: false, workspaceTitle: .tab) == "Playground")
        #expect(workspace.windowTitle(.tab, numbersTabs: true, workspaceTitle: .tab) == "2")
        #expect(workspace.windowTitle(.workspace, numbersTabs: false, workspaceTitle: .directory) == "Playground")

        workspace.tabs[1].title = "top"

        #expect(workspace.windowTitle(.tab, numbersTabs: false, workspaceTitle: .tab) == "top")
    }

    /// The tab strip shows the machine for a tab with neither a name nor a title,
    /// and offers it as what the tab is called without a name.
    @Test func tabStripOfAWorkspaceOnAMachineShowsTheMachineWhereAnotherShowsADirectory() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, machine: "Playground")

        workspace.tabs[0].directory = "/Users/me"
        workspace.tabs[1].name = "Logs"

        let entries = workspace.tabStripEntries(isNumbered: false)

        #expect(entries.map(\.label) == ["Playground", "Logs"])
        #expect(entries.map(\.renamePlaceholder) == ["Playground", "Playground"])
        #expect(entries.map(\.isFallbackLabel) == [false, false])
        #expect(workspace.tabStripEntries(isNumbered: true).map(\.label) == ["1", "Logs"])
    }

    /// A tab on this Mac is as it was: its directory, with the home folder as `~`.
    @Test func fallbackLabelOfATabOnThisMacIsItsDirectory() {
        let tab = WorkspaceTab(id: tabID(1), directory: "/tmp")

        #expect(tab.fallbackLabel(position: 1, isNumbered: false) == "/tmp")
        #expect(tab.fallbackLabel(position: 1, isNumbered: false, in: .machine("Playground")) == "Playground")
        #expect(tab.fallbackLabel(position: 4, isNumbered: true, in: .machine("Playground")) == "4")
    }

    /// A tab of another Mac's catalog is called after its directory as the agent says
    /// it, whole: that Mac's home directory is not this one's. Before the agent said
    /// it, after its machine, never a path of this Mac's.
    @Test func fallbackLabelOfATabOnAnotherMacIsItsDirectoryThere() {
        let home = WorkspaceTab(id: tabID(1), directory: NSHomeDirectory())

        #expect(home.fallbackLabel(position: 1, isNumbered: false, in: .catalogMac("Work")) == NSHomeDirectory())
        #expect(home.directoryName(in: .catalogMac("Work")) == (NSHomeDirectory() as NSString).lastPathComponent)
        #expect(WorkspaceTab(id: tabID(1)).fallbackLabel(position: 1, isNumbered: false, in: .catalogMac("Work")) == "Work")
        #expect(!WorkspaceTab(id: tabID(1)).showsPath(in: .catalogMac("Work")))
        #expect(home.showsPath(in: .catalogMac("Work")))
    }
}
