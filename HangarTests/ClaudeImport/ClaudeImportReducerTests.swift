//
//  ClaudeImportReducerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// The import of Claude Code sessions running elsewhere: its list, and the ticks in its sheet.
struct ClaudeImportReducerTests {
    private let build = RunningClaudeSession.sample(1, folder: "/Users/me/src", name: "fix the build")
    private let notes = RunningClaudeSession.sample(2, folder: "/tmp/notes", isBusy: true)
    private let docs = RunningClaudeSession.sample(3, folder: "/Users/me/docs")

    /// The sheet open on three sessions.
    private func makeSheet(ticked: Set<String> = []) -> ClaudeImport? {
        ClaudeImport(phase: .loaded, sessions: [build, notes, docs], ticked: ticked)
    }

    // MARK: Opening the sheet

    @Test func askingForTheImportOpensTheSheetAndAsksClaudeCode() {
        var claudeImport: ClaudeImport?

        expect(.requested, on: &claudeImport, effects: [.list(ownTabs: [])]) {
            $0 = ClaudeImport()
        }
    }

    @Test func claudeCodeIsAskedTogetherWithWhatRunsInTheWindowsOwnTabs() {
        var claudeImport: ClaudeImport?
        let ownTabs = [WorkspaceTab(id: tabID(1, 1)), WorkspaceTab(id: tabID(2, 3))]

        expect(.requested, on: &claudeImport, ownTabs: ownTabs, effects: [.list(ownTabs: [tabID(1, 1), tabID(2, 3)])]) {
            $0 = ClaudeImport()
        }
    }

    @Test func askingAgainWhileTheSheetIsOpenDoesNothing() {
        var claudeImport = makeSheet()

        expect(.requested, on: &claudeImport)
    }

    @Test func listFillsTheSheetWithNothingTicked() {
        var claudeImport: ClaudeImport? = ClaudeImport()

        expect(.listed([build, notes], ownProcesses: []), on: &claudeImport) {
            $0 = ClaudeImport(phase: .loaded, sessions: [build, notes])
        }
    }

    @Test func sessionThatRunsInOneOfHangarsTabsIsLeftOut() {
        var claudeImport: ClaudeImport? = ClaudeImport()

        // Process 2 is in the foreground of one of Hangar's own tabs.
        expect(.listed([build, notes, docs], ownProcesses: [2]), on: &claudeImport) {
            $0 = ClaudeImport(phase: .loaded, sessions: [build, docs])
        }
    }

    @Test func sessionATabIsKnownToHaveIsLeftOut() {
        var claudeImport: ClaudeImport? = ClaudeImport()

        let ownTabs = [WorkspaceTab(id: tabID(1), claudeSession: ClaudeSession(id: build.id))]

        expect(.listed([build, notes], ownProcesses: []), on: &claudeImport, ownTabs: ownTabs) {
            $0 = ClaudeImport(phase: .loaded, sessions: [notes])
        }
    }

    @Test func listWithNoSessionLeavesTheSheetOpenToSaySo() {
        var claudeImport: ClaudeImport? = ClaudeImport()

        expect(.listed([], ownProcesses: []), on: &claudeImport) {
            $0 = ClaudeImport(phase: .loaded)
        }

        #expect(claudeImport?.isEmpty == true)
    }

    @Test func failureToAskIsShownInTheSheet() {
        var claudeImport: ClaudeImport? = ClaudeImport()

        expect(.listFailed(message: "Claude Code was not found on this Mac."), on: &claudeImport) {
            $0?.phase = .failed(message: "Claude Code was not found on this Mac.")
        }
    }

    @Test func answerForASheetThatWasClosedIsDropped() {
        var claudeImport: ClaudeImport?

        expect(.listed([build], ownProcesses: []), on: &claudeImport)
        expect(.listFailed(message: "late"), on: &claudeImport)
    }

    @Test func answerForASheetThatHasItsListIsDropped() {
        var claudeImport = makeSheet(ticked: [build.id])

        expect(.listed([notes], ownProcesses: []), on: &claudeImport)
        expect(.listFailed(message: "late"), on: &claudeImport)
    }

    // MARK: First launch

    @Test func firstLaunchAsksClaudeCodeWithoutASheet() {
        var claudeImport: ClaudeImport?

        expect(.firstLaunch, on: &claudeImport, effects: [.list(ownTabs: [])]) {
            $0 = ClaudeImport(phase: .probing)
        }

        #expect(claudeImport?.hasSheet == false)
    }

    @Test func firstLaunchWithASessionElsewhereOpensTheSheet() {
        var claudeImport: ClaudeImport? = ClaudeImport(phase: .probing)

        expect(.listed([build, notes], ownProcesses: []), on: &claudeImport) {
            $0 = ClaudeImport(phase: .loaded, sessions: [build, notes])
        }

        #expect(claudeImport?.hasSheet == true)
    }

    @Test func firstLaunchWithoutASessionElsewhereOpensNothing() {
        var nothingRuns: ClaudeImport? = ClaudeImport(phase: .probing)
        var onlyHangarsOwn: ClaudeImport? = ClaudeImport(phase: .probing)

        expect(.listed([], ownProcesses: []), on: &nothingRuns) {
            $0 = nil
        }

        expect(.listed([notes], ownProcesses: [2]), on: &onlyHangarsOwn) {
            $0 = nil
        }
    }

    @Test func failureToAskOnTheFirstLaunchIsNotShown() {
        var claudeImport: ClaudeImport? = ClaudeImport(phase: .probing)

        expect(.listFailed(message: "Claude Code was not found on this Mac."), on: &claudeImport) {
            $0 = nil
        }
    }

    @Test func askingForTheImportWhileTheFirstLaunchStillAsksOpensTheSheetAndAsksAnew() {
        var claudeImport: ClaudeImport? = ClaudeImport(phase: .probing)

        expect(.requested, on: &claudeImport, effects: [.list(ownTabs: [])]) {
            $0 = ClaudeImport()
        }
    }

    @Test func firstLaunchWithAnImportUnderWayAsksNothing() {
        var claudeImport = makeSheet()

        expect(.firstLaunch, on: &claudeImport)
    }

    // MARK: Ticking

    @Test func tickingASessionTicksThatOne() {
        var claudeImport = makeSheet()

        expect(.setTicked(notes.id, true), on: &claudeImport) {
            $0?.ticked = [notes.id]
        }

        #expect(claudeImport?.canImport == true)
    }

    @Test func takingTheTickAwayUnticksIt() {
        var claudeImport = makeSheet(ticked: [build.id, notes.id])

        expect(.setTicked(build.id, false), on: &claudeImport) {
            $0?.ticked = [notes.id]
        }
    }

    @Test func tickingASessionThatIsNotInTheListDoesNothing() {
        var claudeImport = makeSheet()

        expect(.setTicked("no-such-session", true), on: &claudeImport)
    }

    @Test func nothingTickedMeansNothingToImport() {
        #expect(makeSheet()?.canImport == false)
    }

    @Test func tickedSessionsAreInTheOrderOfTheList() {
        #expect(makeSheet(ticked: [docs.id, build.id])?.tickedSessions == [build, docs])
    }

    // MARK: Closing the sheet

    @Test func importClosesTheSheetAndHandsOverTheTickedSessionsInTheOrderOfTheList() {
        var claudeImport = makeSheet(ticked: [docs.id, build.id])

        expect(.confirmed, on: &claudeImport, imports: [build, docs]) {
            $0 = nil
        }
    }

    @Test func importWithNothingTickedHandsOverNothing() {
        var claudeImport = makeSheet()

        expect(.confirmed, on: &claudeImport) {
            $0 = nil
        }
    }

    @Test func cancelClosesTheSheet() {
        var claudeImport = makeSheet(ticked: [build.id])

        expect(.cancelled, on: &claudeImport) {
            $0 = nil
        }
    }

    @Test(arguments: [ClaudeImportAction.cancelled, .confirmed])
    func closingTheSheetWhileClaudeCodeIsAskedEndsTheQuestion(action: ClaudeImportAction) {
        var claudeImport: ClaudeImport? = ClaudeImport()

        expect(action, on: &claudeImport, effects: [.cancelListing]) {
            $0 = nil
        }
    }

    @Test func closingASheetThatSaysWhyClaudeCodeCouldNotBeAskedEndsNothing() {
        var claudeImport: ClaudeImport? = ClaudeImport(phase: .failed(message: "Claude Code was not found on this Mac."))

        expect(.cancelled, on: &claudeImport) {
            $0 = nil
        }
    }

    @Test func closingWithoutAnImportUnderWayDoesNothing() {
        var claudeImport: ClaudeImport?

        expect(.cancelled, on: &claudeImport)
        expect(.confirmed, on: &claudeImport)
    }
}
