//
//  CloseConfirmationTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

struct CloseConfirmationTests {
    @Test func tabQuestionNamesWhatRunsInTheTab() {
        let question = CloseConfirmation(target: .tab(tabID(1)), processNames: ["sleep"])

        #expect(question.title == "Close This Tab?")
        #expect(question.message == "Closing this tab will end what is running in it: sleep.")
        #expect(question.confirmTitle == "Close")
    }

    @Test func questionAboutSeveralTabsNamesWhatRunsInAllOfThem() {
        let question = CloseConfirmation(target: .tabs([tabID(1), tabID(3)], keeping: tabID(2)), processNames: ["sleep", "top"])

        #expect(question.title == "Close These Tabs?")
        #expect(question.message == "Closing these tabs will end what is running in them: sleep and top.")
        #expect(question.confirmTitle == "Close")
    }

    @Test func questionAboutASetOfOneTabReadsAsTheQuestionAboutATab() {
        let question = CloseConfirmation(target: .tabs([tabID(3)], keeping: tabID(2)), processNames: ["sleep"])

        #expect(question.title == "Close This Tab?")
        #expect(question.message == "Closing this tab will end what is running in it: sleep.")
    }

    @Test func workspaceQuestionNamesEverythingThatRunsInIt() {
        let question = CloseConfirmation(target: .workspace(1), processNames: ["sleep", "top"])

        #expect(question.title == "Close This Workspace?")
        #expect(question.message == "Closing this workspace will end what is running in it: sleep and top.")
        #expect(question.confirmTitle == "Close")
    }

    @Test func quitQuestionAsksToQuit() {
        let question = CloseConfirmation(target: .app, processNames: ["claude", "vim", "sleep"])

        #expect(question.title == "Quit Hangar?")
        #expect(question.message == "Quitting will end what is running: claude, vim, and sleep.")
        #expect(question.confirmTitle == "Quit")
    }
}
