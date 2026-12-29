//
//  WindowSheetTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// The window shows one sheet or alert at a time: the one that is up, and once that went
/// the next in the order of `WindowSheet`.
struct WindowSheetTests {
    /// This Mac's catalog and a Mac's in the list, with nothing up.
    private static func window() -> WorkspacesState {
        ListedMachineSamples.both()
    }

    /// Gives a sheet something to show, whatever else there is.
    private static func want(_ sheet: WindowSheet, in state: inout WorkspacesState) {
        switch sheet {
        case .directoryPanel:
            state.recentDirectories.isChoosing = true

        case .newFolder:
            state.newFolderPrompt = NewFolderPrompt(section: .thisMac, workspace: nil)

        case .ghosttyImport:
            state.ghosttyImport = .offered

        case .claudeSkill:
            state.claudeSkill = .claudeMissing

        case .claudeImport:
            state.claudeImport = ClaudeImport()

        case .machinesQuestion:
            let machine = ListedMachineSamples.work

            state.remotes.question = RemotesQuestion(edit: .remove(machine.id), machine: machine, endsAtLogout: false, isInSettings: false)

        case .configFailure:
            state.configOpenFailure = "no editor"

        case .machinesFailure:
            state.remotes.writeFailure = "no space"

        case .agentUpdate:
            state.agentUpdateNotice = AgentUpdateNotice(machines: [AgentUpdateNotice.Machine(name: "Work", kind: .mac)])
            state.agentUpdateNoticeIsDue = true

        case .clipboard:
            guard let tab = state.focusedTab else {
                Issue.record("No tab is in front.")

                return
            }

            state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.phase = .attached
            state.workspaces[id: tab.workspace]?.tabs[id: tab]?.clipboard.wait(for: .write, text: "hi", asksForAttention: false)
        }
    }

    /// The sheets that wait for others, as the views would show them now.
    private static func shown(_ state: WorkspacesState) -> [WindowSheet] {
        var shown: [WindowSheet] = []

        if state.claudeImportSheet != nil { shown.append(.claudeImport) }
        if state.ownRemotesQuestion != nil { shown.append(.machinesQuestion) }
        if state.configFailureToShow != nil { shown.append(.configFailure) }
        if state.machinesFailureToShow != nil { shown.append(.machinesFailure) }
        if state.agentUpdateNoticeToShow != nil { shown.append(.agentUpdate) }
        if state.clipboardSheet != nil { shown.append(.clipboard) }

        return shown
    }

    /// Those that wait for others: what else there is, is refused while one is up.
    private static let waiting: [WindowSheet] = [.claudeImport, .machinesQuestion, .configFailure, .machinesFailure, .agentUpdate, .clipboard]

    @Test func nothingIsShownWithoutAReason() {
        #expect(Self.window().sheetToShow == nil)
        #expect(Self.shown(Self.window()).isEmpty)
    }

    @Test(arguments: WindowSheet.allCases)
    func oneThatIsAloneIsShown(sheet: WindowSheet) {
        var state = Self.window()

        Self.want(sheet, in: &state)

        #expect(state.sheetToShow == sheet)
        #expect(Self.shown(state) == (Self.waiting.contains(sheet) ? [sheet] : []))
    }

    private static let question = CloseConfirmation(target: .workspace(1), processNames: ["top"])

    /// Of any two that come together only the first in the order is shown.
    @Test func ofAnyTwoThatComeTogetherTheFirstIsShownAlone() {
        let sheets = WindowSheet.allCases

        for (index, first) in sheets.enumerated() {
            for second in sheets.dropFirst(index + 1) {
                var state = Self.window()

                Self.want(second, in: &state)
                Self.want(first, in: &state)

                #expect(state.sheetToShow == first, "\(first) before \(second)")
                #expect(Self.shown(state) == (Self.waiting.contains(first) ? [first] : []), "\(first) before \(second)")
            }
        }
    }

    /// Whatever comes, wherever it is in the order: the person may be in the middle of the
    /// one that is up.
    @Test func theOneThatIsUpStaysAndTheOtherFollowsOnceItWent() {
        for up in WindowSheet.allCases {
            for other in WindowSheet.allCases where other != up {
                var state = Self.window()

                Self.want(up, in: &state)
                state.followSheets()
                Self.want(other, in: &state)
                state.followSheets()

                #expect(state.sheetToShow == up, "\(other) over \(up)")
                #expect(Self.shown(state) == (Self.waiting.contains(up) ? [up] : []), "\(other) over \(up)")
            }
        }
    }

    /// The question before closing hangs on the sheet that is up, which must stay.
    @Test(arguments: WindowSheet.allCases)
    func theQuestionBeforeClosingTakesNoSheetAway(sheet: WindowSheet) {
        var state = Self.window()

        Self.want(sheet, in: &state)
        state.followSheets()
        state.closing.confirmation = Self.question
        state.followSheets()

        #expect(state.sheetToShow == sheet)
    }

    @Test(arguments: WindowSheet.allCases)
    func noSheetComesUpWhileTheQuestionBeforeClosingIsThere(sheet: WindowSheet) {
        var state = Self.window()

        state.closing.confirmation = Self.question
        state.followSheets()
        Self.want(sheet, in: &state)
        state.followSheets()

        #expect(state.sheetToShow == nil)
        #expect(state.isAskingSomething)

        state.closing.confirmation = nil

        #expect(state.sheetToShow == sheet)
    }

    /// Any action notes what is up.
    @Test func anActionNotesTheSheetThatIsUp() {
        var state = Self.window()

        Self.want(.agentUpdate, in: &state)
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))
        Self.want(.configFailure, in: &state)

        #expect(state.sheetToShow == .agentUpdate)
    }

    /// What waits is not put away by a view that lets go of it.
    @Test @MainActor func aSheetThatWaitsIsNotDismissed() {
        let store = WorkspacesStore.preview()

        store.send(.recentDirectories(.chooseRequested))
        store.send(.config(.openFailed(message: "no editor")))
        #expect(store.isChoosingDirectory)
        #expect(store.configOpenFailure == nil)

        store.configOpenFailure = nil
        store.isChoosingDirectory = false
        #expect(store.configOpenFailure == "no editor")

        store.configOpenFailure = nil
        #expect(store.state.configOpenFailure == nil)
    }

    @Test func theyFollowOneAnother() {
        var state = Self.window()

        for sheet in WindowSheet.allCases {
            Self.want(sheet, in: &state)
        }

        state.recentDirectories.isChoosing = false
        state.newFolderPrompt = nil
        state.ghosttyImport = .idle
        state.claudeSkill = .idle
        #expect(Self.shown(state) == [.claudeImport])

        state.claudeImport = nil
        #expect(Self.shown(state) == [.machinesQuestion])

        state.remotes.question = nil
        #expect(Self.shown(state) == [.configFailure])

        state.configOpenFailure = nil
        #expect(Self.shown(state) == [.machinesFailure])

        state.remotes.writeFailure = nil
        #expect(Self.shown(state) == [.agentUpdate])

        state.agentUpdateNotice = nil
        #expect(Self.shown(state) == [.clipboard])
    }

    @Test func aQuestionInTheSettingsAndAnImportThatOnlyLooksHaveNoSheetHere() {
        var state = Self.window()
        let machine = ListedMachineSamples.work

        state.remotes.question = RemotesQuestion(edit: .remove(machine.id), machine: machine, endsAtLogout: false, isInSettings: true)
        state.claudeImport = ClaudeImport(phase: .probing)

        #expect(state.sheetToShow == nil)
    }

    /// What the person asks for would take a sheet away that is up, or be lost behind it.
    @Test(arguments: WindowSheet.allCases)
    func whatThePersonAsksForIsRefusedWhileOneIsUp(sheet: WindowSheet) {
        var state = Self.window()

        #expect(AppCommand.newFolder.isEnabled(in: state))
        #expect(AppCommand.importClaudeSessions.isEnabled(in: state))
        #expect(AppCommand.configureWithClaude.isEnabled(in: state))
        #expect(state.canChooseDirectory)

        Self.want(sheet, in: &state)

        #expect(!AppCommand.newFolder.isEnabled(in: state))
        #expect(!AppCommand.importClaudeSessions.isEnabled(in: state))
        #expect(!AppCommand.configureWithClaude.isEnabled(in: state))
        #expect(!state.canChooseDirectory)
    }
}
