//
//  ClaudeImportReducerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// The sheet that brings over Claude Code sessions running elsewhere, and what "Import"
/// does to the window.
struct ClaudeImportReducerTests {
    private let build = RunningClaudeSession.sample(1, folder: "/Users/me/src", name: "fix the build")
    private let notes = RunningClaudeSession.sample(2, folder: "/tmp/notes", isBusy: true)
    private let docs = RunningClaudeSession.sample(3, folder: "/Users/me/docs")

    /// One workspace with one tab, as after a launch.
    private func makeState() -> WorkspacesState {
        WorkspacesState(workspaces: [.sample(tabs: [1], selected: 1)], selection: 1, createdCount: 1)
    }

    /// That state with the sheet open on three sessions.
    private func makeStateWithSheet(ticked: Set<String> = []) -> WorkspacesState {
        var state = makeState()

        state.claudeImport = ClaudeImport(phase: .loaded, sessions: [build, notes, docs], ticked: ticked)

        return state
    }

    // MARK: Opening the sheet

    @Test func askingForTheImportOpensTheSheetAndAsksClaudeCode() {
        var state = makeState()

        expect(.claudeImport(.requested), on: &state, effects: [.claudeImport(.list)]) {
            $0.claudeImport = ClaudeImport()
        }
    }

    @Test func askingAgainWhileTheSheetIsOpenDoesNothing() {
        var state = makeStateWithSheet()

        expect(.claudeImport(.requested), on: &state)
    }

    @Test func listFillsTheSheetWithNothingTicked() {
        var state = makeState()

        state.claudeImport = ClaudeImport()

        expect(.claudeImport(.listed([build, notes], ownProcesses: [])), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded, sessions: [build, notes])
        }
    }

    @Test func sessionThatRunsInOneOfHangarsTabsIsLeftOut() {
        var state = makeState()

        state.claudeImport = ClaudeImport()

        // Process 2 is in the foreground of one of Hangar's own tabs.
        expect(.claudeImport(.listed([build, notes, docs], ownProcesses: [2])), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded, sessions: [build, docs])
        }
    }

    @Test func sessionATabIsKnownToHaveIsLeftOut() {
        var state = makeState()

        state.workspaces[0].tabs[0].claudeSession = ClaudeSession(id: build.id)
        state.claudeImport = ClaudeImport()

        expect(.claudeImport(.listed([build, notes], ownProcesses: [])), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded, sessions: [notes])
        }
    }

    @Test func listWithNoSessionLeavesTheSheetOpenToSaySo() {
        var state = makeState()

        state.claudeImport = ClaudeImport()

        expect(.claudeImport(.listed([], ownProcesses: [])), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded)
        }

        #expect(state.claudeImport?.isEmpty == true)
    }

    @Test func failureToAskIsShownInTheSheet() {
        var state = makeState()

        state.claudeImport = ClaudeImport()

        expect(.claudeImport(.listFailed(message: "Claude Code was not found on this Mac.")), on: &state) {
            $0.claudeImport?.phase = .failed(message: "Claude Code was not found on this Mac.")
        }
    }

    @Test func answerForASheetThatWasClosedIsDropped() {
        var state = makeState()

        expect(.claudeImport(.listed([build], ownProcesses: [])), on: &state)
        expect(.claudeImport(.listFailed(message: "late")), on: &state)
    }

    // MARK: First launch

    @Test func firstLaunchWithASessionElsewhereOpensTheSheet() {
        var state = makeState()

        expect(.claudeImport(.firstLaunchListed([build, notes], ownProcesses: [])), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded, sessions: [build, notes])
        }
    }

    @Test func firstLaunchWithoutASessionElsewhereOpensNothing() {
        var state = makeState()

        expect(.claudeImport(.firstLaunchListed([], ownProcesses: [])), on: &state)
        expect(.claudeImport(.firstLaunchListed([notes], ownProcesses: [2])), on: &state)
    }

    @Test func sheetWaitsWhileGhosttysSettingsAreAskedAbout() {
        var state = makeStateWithSheet()

        #expect(state.showsClaudeImport)

        state.ghosttyImport = .offered

        #expect(!state.showsClaudeImport)

        state.ghosttyImport = .idle

        #expect(state.showsClaudeImport)
        #expect(!makeState().showsClaudeImport)
    }

    // MARK: Ticking

    @Test func tickingASessionTicksThatOne() {
        var state = makeStateWithSheet()

        expect(.claudeImport(.setTicked(notes.id, true)), on: &state) {
            $0.claudeImport?.ticked = [notes.id]
        }

        #expect(state.claudeImport?.canImport == true)
    }

    @Test func takingTheTickAwayUnticksIt() {
        var state = makeStateWithSheet(ticked: [build.id, notes.id])

        expect(.claudeImport(.setTicked(build.id, false)), on: &state) {
            $0.claudeImport?.ticked = [notes.id]
        }
    }

    @Test func tickingASessionThatIsNotInTheListDoesNothing() {
        var state = makeStateWithSheet()

        expect(.claudeImport(.setTicked("no-such-session", true)), on: &state)
    }

    @Test func nothingTickedMeansNothingToImport() {
        #expect(makeStateWithSheet().claudeImport?.canImport == false)
    }

    // MARK: Importing

    @Test func importGivesEachTickedSessionAWorkspaceThatResumesItInItsFolder() {
        var state = makeStateWithSheet(ticked: [docs.id, build.id])

        expect(
            .claudeImport(.confirmed),
            on: &state,
            effects: [
                .tabs(.startSession(tabID(2, 1))),
                .tabs(.enterCommand(tabID(2, 1), "claude --resume \(build.id)")),
                .tabs(.startSession(tabID(3, 1))),
                .tabs(.enterCommand(tabID(3, 1), "claude --resume \(docs.id)")),
            ]
        ) {
            $0.claudeImport = nil
            $0.createdCount = 3

            // In the order of the list, after the workspaces that were there.
            $0.workspaces += [
                Workspace(
                    id: 2,
                    number: 2,
                    tabs: [WorkspaceTab(id: tabID(2, 1), directory: "/Users/me/src")],
                    selectedTab: tabID(2, 1),
                    createdTabCount: 1
                ),
                Workspace(
                    id: 3,
                    number: 3,
                    tabs: [WorkspaceTab(id: tabID(3, 1), directory: "/Users/me/docs")],
                    selectedTab: tabID(3, 1),
                    createdTabCount: 1
                ),
            ]

            // The first imported workspace is selected.
            $0.selection = 2
        }
    }

    @Test func sessionWithoutAConversationIsStartedAnewInItsFolder() {
        var fresh = notes

        fresh.hasConversation = false

        var state = makeState()

        state.claudeImport = ClaudeImport(phase: .loaded, sessions: [fresh], ticked: [fresh.id])

        let effects = workspacesReduce(state: &state, action: .claudeImport(.confirmed))

        #expect(effects == [.tabs(.startSession(tabID(2, 1))), .tabs(.enterCommand(tabID(2, 1), "claude"))])
        #expect(state.workspaces[1].tabs[0].directory == "/tmp/notes")
    }

    @Test func importWithNothingTickedOnlyClosesTheSheet() {
        var state = makeStateWithSheet()

        expect(.claudeImport(.confirmed), on: &state) {
            $0.claudeImport = nil
        }
    }

    @Test func cancelChangesNothingButTheSheet() {
        var state = makeStateWithSheet(ticked: [build.id])

        expect(.claudeImport(.cancelled), on: &state) {
            $0.claudeImport = nil
        }
    }

    @Test func sessionWhoseIdIsNotOneOfClaudeCodesIsNotImported() {
        var state = makeState()
        let odd = RunningClaudeSession(id: "$(rm -rf ~)", pid: 9, folder: "/tmp", name: nil, isBusy: false, startedAt: .distantPast)

        state.claudeImport = ClaudeImport(phase: .loaded, sessions: [odd], ticked: [odd.id])

        expect(.claudeImport(.confirmed), on: &state) {
            $0.claudeImport = nil
        }
    }

    @Test func importedWorkspacesAreSavedWithTheLayout() {
        var state = makeStateWithSheet(ticked: [build.id])

        state.layoutPhase = .loaded

        let effects = workspacesReduce(state: &state, action: .claudeImport(.confirmed))

        #expect(effects.last == .scheduleLayoutSave)
    }
}
