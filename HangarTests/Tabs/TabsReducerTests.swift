//
//  TabsReducerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

struct TabsReducerTests {
    /// The settings with nothing changed: new tabs inherit the selected tab's directory.
    private let config = Config()

    private func numbers(of workspace: Workspace) -> [Int] {
        workspace.tabs.map(\.id.number)
    }

    // MARK: addTab

    @Test func addingTabAppendsItWithTheNextNumber() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(numbers(of: workspace) == [1, 2, 3])
    }

    @Test func addingTabSelectsIt() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func addingTabStartsItsSession() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(effects == [.startSession(tabID(3))])
    }

    @Test func addedTabHasNoDirectorySoItStartsAtHome() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(workspace.tabs[1].directory == nil)
    }

    // MARK: newTab

    @Test func newTabAsksWhereTheSelectedTabsShellIsAndAddsNothingYet() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .newTab)

        #expect(workspace == before)
        #expect(effects == [.checkDirectoryForNewTab(tabID(2))])
    }

    @Test func newTabWithoutASelectedTabIsAddedAtOnceAtHome() {
        var workspace = Workspace.sample(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .newTab)

        #expect(numbers(of: workspace) == [1])
        #expect(workspace.tabs[0].directory == nil)
        #expect(effects == [.startSession(tabID(1))])
    }

    @Test func newTabIsAddedAtOnceAtHomeWhenInheritingIsOff() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)
        let config = Config(values: ["tab-inherit-working-directory": ["false"]])

        let effects = tabsReduce(workspace: &workspace, config: config, action: .newTab)

        #expect(numbers(of: workspace) == [1, 2, 3])
        #expect(workspace.tabs[2].directory == nil)
        #expect(effects == [.startSession(tabID(3))])
    }

    @Test func newTabStartsInTheDirectoryThatWasFound() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .newTabDirectoryChecked("/Users/me/src"))

        #expect(numbers(of: workspace) == [1, 2, 3])
        #expect(workspace.tabs[2].directory == "/Users/me/src")
        #expect(workspace.selectedTab == tabID(3))
        #expect(effects == [.startSession(tabID(3))])
    }

    @Test func newTabStartsAtHomeWhenTheDirectoryIsNotKnown() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .newTabDirectoryChecked(nil))

        #expect(numbers(of: workspace) == [1, 2])
        #expect(workspace.tabs[1].directory == nil)
        #expect(effects == [.startSession(tabID(2))])
    }

    // MARK: addTab, numbering

    @Test func addingTabNeverReusesTheNumberOfAClosedOne() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(2)))
        tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(numbers(of: workspace) == [1, 3])
    }

    @Test func addingTabGivesItAnIdInsideItsWorkspace() {
        var workspace = Workspace.sample(id: 7)

        tabsReduce(workspace: &workspace, config: config, action: .addTab())

        #expect(workspace.tabs.first?.id == WorkspaceTab.ID(workspace: 7, number: 1))
    }

    // MARK: requestCloseTab

    @Test func requestingToCloseTabChecksForARunningProcessFirst() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .requestCloseTab(tabID(2)))

        #expect(workspace == before)
        #expect(effects == [.checkRunningProcesses(.tab(tabID(2)), tabs: [tabID(2)])])
    }

    @Test func requestingToCloseUnknownTabDoesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .requestCloseTab(tabID(99)))

        #expect(effects.isEmpty)
    }

    // MARK: Closing several tabs

    @Test func askingToCloseOtherTabsChecksEveryTabButThatOne() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1)

        expect(
            .requestCloseOtherTabs(tabID(2)),
            on: &workspace,
            effects: [
                .checkRunningProcesses(
                    .tabs([tabID(1), tabID(3), tabID(4)], keeping: tabID(2)),
                    tabs: [tabID(1), tabID(3), tabID(4)]
                ),
            ]
        )
    }

    @Test func askingToCloseOtherTabsOfTheOnlyTabDoesNothing() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        expect(.requestCloseOtherTabs(tabID(1)), on: &workspace)
    }

    @Test func askingToCloseOtherTabsOfAnUnknownTabDoesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(.requestCloseOtherTabs(tabID(9)), on: &workspace)
    }

    @Test func askingToCloseTabsToTheRightChecksTheTabsAfterThatOne() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1)

        expect(
            .requestCloseTabsToTheRight(tabID(2)),
            on: &workspace,
            effects: [.checkRunningProcesses(.tabs([tabID(3), tabID(4)], keeping: tabID(2)), tabs: [tabID(3), tabID(4)])]
        )
    }

    @Test func askingToCloseTabsToTheRightOfTheLastTabDoesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        expect(.requestCloseTabsToTheRight(tabID(3)), on: &workspace)
    }

    @Test func closingOtherTabsLeavesTheKeptTabSelected() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3)

        expect(
            .closeTabs([tabID(1), tabID(3)], keeping: tabID(2)),
            on: &workspace,
            effects: [.endSession(tabID(1)), .endSession(tabID(3))]
        ) {
            $0.tabs = [WorkspaceTab(id: tabID(2))]
            $0.selectedTab = tabID(2)
        }
    }

    @Test func closingTabsToTheRightSelectsTheKeptTabEvenWhenTheSelectedOneStays() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1)

        expect(
            .closeTabs([tabID(3), tabID(4)], keeping: tabID(2)),
            on: &workspace,
            effects: [.endSession(tabID(3)), .endSession(tabID(4))]
        ) {
            $0.tabs = [WorkspaceTab(id: tabID(1)), WorkspaceTab(id: tabID(2))]
            $0.selectedTab = tabID(2)
        }
    }

    @Test func closingTabsSkipsOneThatIsAlreadyGone() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(.closeTabs([tabID(2), tabID(7)], keeping: tabID(1)), on: &workspace, effects: [.endSession(tabID(2))]) {
            $0.tabs = [WorkspaceTab(id: tabID(1))]
        }
    }

    // MARK: closeTab

    @Test func closingSelectedTabSelectsTheOneThatTakesItsPlace() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(2)))

        #expect(numbers(of: workspace) == [1, 3])
        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func closingSelectedLastTabSelectsTheNewLast() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3)

        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(3)))

        #expect(workspace.selectedTab == tabID(2))
    }

    @Test func closingUnselectedTabKeepsTheSelection() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3)

        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(1)))

        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func closingTheOnlyTabLeavesTheWorkspaceEmpty() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(1)))

        #expect(workspace.tabs.isEmpty)
        #expect(workspace.selectedTab == nil)
    }

    @Test func closingTabEndsItsSession() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(2)))

        #expect(effects == [.endSession(tabID(2))])
    }

    @Test func closingUnknownTabChangesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(99)))

        #expect(workspace == before)
        #expect(effects.isEmpty)
    }

    // MARK: selectTab

    @Test func selectingTabUpdatesTheSelection() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .selectTab(tabID(3)))

        #expect(workspace.selectedTab == tabID(3))
        #expect(effects.isEmpty)
    }

    // MARK: Selecting with the keyboard

    @Test func goingToATabSelectsTheOneAtThatPosition() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 4)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .goToTab(2))

        // The position counts along the strip from 1; it is not the tab's number.
        #expect(workspace.selectedTab == tabID(7))
        #expect(effects.isEmpty)
    }

    @Test(arguments: [0, 4, 8])
    func goingToAPositionWithoutATabChangesNothing(position: Int) {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 4)
        let before = workspace

        tabsReduce(workspace: &workspace, config: config, action: .goToTab(position))

        #expect(workspace == before)
    }

    @Test func selectingTheLastTabSelectsTheOneAtTheEnd() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, config: config, action: .selectLastTab)

        #expect(workspace.selectedTab == tabID(9))
    }

    @Test func selectingTheNextTabMovesOneToTheRight() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, config: config, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(7))
    }

    @Test func selectingTheNextTabAtTheEndWrapsToTheFirst() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 9)

        tabsReduce(workspace: &workspace, config: config, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(4))
    }

    @Test func selectingThePreviousTabMovesOneToTheLeft() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 9)

        tabsReduce(workspace: &workspace, config: config, action: .selectPreviousTab)

        #expect(workspace.selectedTab == tabID(7))
    }

    @Test func selectingThePreviousTabAtTheStartWrapsToTheLast() {
        var workspace = Workspace.sample(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, config: config, action: .selectPreviousTab)

        #expect(workspace.selectedTab == tabID(9))
    }

    @Test func steppingWithOneTabKeepsItSelected() {
        var workspace = Workspace.sample(tabs: [4], selected: 4)

        tabsReduce(workspace: &workspace, config: config, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(4))
    }

    @Test(arguments: [TabsAction.selectNextTab, .selectPreviousTab, .selectLastTab, .goToTab(1)])
    func selectingInAWorkspaceWithoutTabsChangesNothing(action: TabsAction) {
        var workspace = Workspace.sample(tabs: [], selected: nil)
        let before = workspace

        tabsReduce(workspace: &workspace, config: config, action: action)

        #expect(workspace == before)
    }

    // MARK: moveTabs

    @Test func movingTabBeforeAnotherPutsItInFront() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .moveTabs([tabID(3)], before: tabID(1)))

        #expect(numbers(of: workspace) == [3, 1, 2])
    }

    @Test func movingTabWithoutTargetPutsItAtTheEnd() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .moveTabs([tabID(1)], before: nil))

        #expect(numbers(of: workspace) == [2, 3, 1])
    }

    @Test func movingSelectedTabKeepsItSelected() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .moveTabs([tabID(1)], before: nil))

        #expect(workspace.selectedTab == tabID(1))
        #expect(effects.isEmpty)
    }

    // MARK: titleChanged

    @Test func titleChangeSetsTheTitleOfThatTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .titleChanged("vim")))

        #expect(workspace.tabs.map(\.title) == [nil, "vim"])
        #expect(effects.isEmpty)
    }

    @Test(arguments: ["", " ", "\t\n"])
    func emptyTitleClearsTheTitleThatWasSet(empty: String) {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .titleChanged("Claude Code")))
        let effects = tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .titleChanged(empty)))

        #expect(workspace.tabs.map(\.title) == [nil, nil])
        #expect(effects.isEmpty)
    }

    @Test func titleIsKeptAsTheTerminalReportedIt() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(1), .titleChanged(" vim ")))

        #expect(workspace.tabs[0].title == " vim ")
    }

    @Test func titleChangeForUnknownTabChangesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(99), .titleChanged("vim")))

        #expect(workspace == before)
    }

    // MARK: programStatusChanged

    @Test func statusThatAProgramReportsIsRecordedOnThatTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(.working))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        ) {
            $0.tabs[1].status = .claudeCode(.working)
        }
    }

    @Test(arguments: [
        (ProgramActivity.blocked, Attention.needsInput),
        (.done, .finished),
        (.failed, .failed),
    ])
    func programThatStopsMakesItsTabAskForAttention(activity: ProgramActivity, attention: Attention) {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, claudeCode: [2])

        workspace.tabs[1].status = .claudeCode(.working)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(activity))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        ) {
            $0.tabs[1].status = .claudeCode(activity)
        }

        #expect(workspace.tabs[1].attention == attention)
    }

    @Test func programThatGoesOnStopsItsTabAsking() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].status = .claudeCode(.blocked)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(.working))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        ) {
            $0.tabs[1].status = .claudeCode(.working)
        }

        #expect(workspace.tabs[1].attention == nil)
    }

    @Test func reportThatRepeatsTheActivityDoesNotBringBackAMarkThatWasSeen() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].status = .claudeCode(.done)
        workspace.tabs[1].outcomeWasSeen = true

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(.done))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        )

        #expect(workspace.tabs[1].attention == nil)
    }

    /// The person saw that the program had finished. What it finishes next is news again.
    @Test func whatAProgramTakesUpNextHasNotBeenSeenYet() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].status = .claudeCode(.done)
        workspace.tabs[1].outcomeWasSeen = true

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(.working))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        ) {
            $0.tabs[1].status = .claudeCode(.working)
            $0.tabs[1].outcomeWasSeen = false
        }
    }

    @Test func programThatIsGoneIsForgottenWithWhatItAskedFor() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].status = .claudeCode(.done)

        expect(.terminal(tabID(2), .programStatusChanged(nil)), on: &workspace) {
            $0.tabs[1].status = nil
        }

        #expect(workspace.tabs[1].attention == nil)
    }

    @Test func statusOfUnknownTabChangesNothing() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(.terminal(tabID(99), .programStatusChanged(.claudeCode())), on: &workspace)
    }

    @Test func tabThatReportsClaudeCodeIsRunningIt() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 1, claudeCode: [2])

        #expect(workspace.tabs.map(\.isRunningClaudeCode) == [false, true])
    }

    @Test func tabThatReportsAnotherProgramIsNotRunningClaudeCode() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].status = ProgramStatus(program: "codex", activity: .working)

        #expect(!workspace.tabs[0].isRunningClaudeCode)
    }

    // MARK: renameTab

    @Test func renamingTabSetsItsName() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(2), "Deploy"))

        #expect(workspace.tabs.map(\.name) == [nil, "Deploy"])
        #expect(effects.isEmpty)
    }

    @Test func renamingTabTrimsSpaceAroundTheName() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(1), "  Deploy \n"))

        #expect(workspace.tabs[0].name == "Deploy")
    }

    @Test func renamingTabToNothingMakesItUnnamedAgain() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(1), "Deploy"))
        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(1), "   "))

        #expect(workspace.tabs[0].name == nil)
    }

    @Test func renamingUnknownTabChangesNothing() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(99), "Deploy"))

        #expect(workspace == before)
    }

    @Test func namedTabKeepsItsNameWhenTabsCloseAndMove() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(3), "Deploy"))
        tabsReduce(workspace: &workspace, config: config, action: .closeTab(tabID(1)))
        tabsReduce(workspace: &workspace, config: config, action: .moveTabs([tabID(3)], before: tabID(2)))

        #expect(workspace.tabs.map(\.name) == ["Deploy", nil])
    }

    // MARK: label

    @Test func labelPrefersThePersonsNameOverTheTerminalsTitle() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(1), .titleChanged("vim")))
        #expect(workspace.tabs[0].label == "vim")

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(1), "Deploy"))
        #expect(workspace.tabs[0].label == "Deploy")

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(1), .titleChanged("top")))
        #expect(workspace.tabs[0].label == "Deploy")

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(1), ""))
        #expect(workspace.tabs[0].label == "top")
    }

    @Test func clearedTitleLeavesTheTabToItsFallbackUnlessItIsNamed() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .renameTab(tabID(2), "Deploy"))
        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(1), .titleChanged("Claude Code")))
        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .titleChanged("Claude Code")))
        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(1), .titleChanged("")))
        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .titleChanged("")))

        #expect(workspace.tabs.map(\.label) == [nil, "Deploy"])
    }

    @Test func tabWithNeitherNameNorTitleHasNoLabel() {
        let workspace = Workspace.sample(tabs: [1], selected: 1)

        #expect(workspace.tabs[0].label == nil)
    }

    // MARK: focusTerminal

    @Test func focusingTheTerminalTargetsTheSelectedTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .focusTerminal)

        #expect(workspace == before)
        #expect(effects == [.focusTerminal(tabID(2))])
    }

    // MARK: What a terminal reports

    @Test func shellThatEndedClosesItsTab() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .exited(code: 0, ranFor: .seconds(60))))

        #expect(numbers(of: workspace) == [1, 3])
        #expect(workspace.selectedTab == tabID(3))
        #expect(effects == [.endSession(tabID(2))])
    }

    @Test func shellThatEndedWithAnErrorClosesItsTabToo() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .exited(code: 1, ranFor: .seconds(60))))

        #expect(numbers(of: workspace) == [1])
    }

    @Test func shellThatEndedRightAfterItStartedKeepsItsTabAndSaysSo() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        // Nothing about the tabs changes; the terminal is asked to show a message.
        expect(
            .terminal(tabID(2), .exited(code: 127, ranFor: .milliseconds(40))),
            on: &workspace,
            effects: [.showExitMessage(tabID(2), code: 127)]
        )
    }

    @Test func shellEndedBySignalRightAfterItStartedKeepsItsTabToo() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        expect(
            .terminal(tabID(1), .exited(code: nil, ranFor: .milliseconds(900))),
            on: &workspace,
            effects: [.showExitMessage(tabID(1), code: nil)]
        )
    }

    @Test func shellThatRanForASecondClosesItsTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(
            .terminal(tabID(2), .exited(code: 0, ranFor: .seconds(1))),
            on: &workspace,
            effects: [.endSession(tabID(2))]
        ) { workspace in
            workspace.tabs.removeLast()
        }
    }

    @Test func shellThatEndedAfterAnUnknownTimeClosesItsTab() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(
            .terminal(tabID(2), .exited(code: 0, ranFor: nil)),
            on: &workspace,
            effects: [.endSession(tabID(2))]
        ) { workspace in
            workspace.tabs.removeLast()
        }
    }

    @Test func reportFromATerminalWhoseTabIsGoneChangesNothing() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(9), .exited(code: nil, ranFor: .seconds(60))))

        #expect(workspace == before)
        #expect(effects.isEmpty)
    }

    // MARK: Directory and fallback label

    @Test func directoryFoundForATabIsRecorded() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(2), .commandEntered(directory: "/tmp")))

        #expect(workspace.tabs.map(\.directory) == [nil, "/tmp"])
        #expect(effects.isEmpty)
    }

    @Test func commandEnteredWhereTheShellCannotTellLeavesTheDirectoryAsItWas() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].directory = "/tmp"

        expect(.terminal(tabID(2), .commandEntered(directory: nil)), on: &workspace)
    }

    @Test func directoryFoundForAnUnknownTabChangesNothing() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, config: config, action: .terminal(tabID(9), .commandEntered(directory: "/tmp")))

        #expect(workspace == before)
    }

    @Test func numberedTabFallsBackToItsPosition() {
        let tab = WorkspaceTab(id: tabID(7), directory: "/tmp")

        #expect(tab.fallbackLabel(position: 2, isNumbered: true) == "2")
    }

    @Test func unnumberedTabFallsBackToItsDirectory() {
        let tab = WorkspaceTab(id: tabID(7), directory: "/private/tmp")

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "/private/tmp")
    }

    @Test func directoryUnderHomeIsShownWithATilde() {
        let tab = WorkspaceTab(id: tabID(7), directory: NSHomeDirectory() + "/src/hangar")

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "~/src/hangar")
    }

    @Test func unnumberedTabWithoutAKnownDirectoryShowsHome() {
        let tab = WorkspaceTab(id: tabID(7))

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "~")
    }

    @Test func clearingTheScreenTargetsTheSelectedTabAndChangesNoState() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, config: config, action: .clearScreen)

        #expect(workspace == before)
        #expect(effects == [.clearScreen(tabID(2))])
    }

    @Test func clearingTheScreenWithoutTabsDoesNothing() {
        var workspace = Workspace.sample(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .clearScreen)

        #expect(effects.isEmpty)
    }

    @Test func focusingTheTerminalWithoutTabsDoesNothing() {
        var workspace = Workspace.sample(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, config: config, action: .focusTerminal)

        #expect(effects.isEmpty)
    }
}
