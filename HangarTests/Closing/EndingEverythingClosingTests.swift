//
//  EndingEverythingClosingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// The question before "End All Sessions and Quit" as the closing has it: asked
/// whatever runs, answered with the holders left behind or without, and worded.
struct EndingEverythingClosingTests {
    private let target = CloseTarget.everything(otherMachines: ["Work", "Playground"], leftovers: 2)

    @Test func endingEverythingIsAskedAboutAlsoWhenNothingRuns() {
        var closing = ClosingState()
        let question = CloseConfirmation(target: target, processNames: [])

        expect(.runningProcessesChecked(target: target, processNames: []), on: &closing, effects: [.ask(question)]) {
            $0.confirmation = question
        }
    }

    @Test(arguments: [ClosingAction.confirmed, .confirmedWithLeftovers])
    func aYesHandsEverythingBackAndDoesNotQuitYet(answer: ClosingAction) {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: ["top"]))

        expect(answer, on: &closing, toClose: target) {
            $0.confirmation = nil
        }
    }

    @Test func aNoLeavesEverythingAndAnswersNoQuit() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: ["top"]))

        expect(.cancelled, on: &closing) {
            $0.confirmation = nil
        }
    }

    @Test func aRequestToQuitWhileItIsAskedIsAnsweredNo() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: []))

        expect(.quitRequested(isSystemShutdown: false), on: &closing, effects: [.answerQuit(false)])
    }

    @Test func theQuestionSaysWhatRunsWhatComesBackAndWhatIsLeftRunning() {
        let question = CloseConfirmation(target: target, processNames: ["top", "claude"])

        #expect(question.title == "End All Sessions and Quit?")
        #expect(question.confirmTitle == "End All and Quit")
        #expect(question.message.contains("Programs run in 2 of this Mac's tabs, and end: top and claude."))
        #expect(question.message.contains("this Mac's workspaces and tabs are removed"))
        #expect(question.message.contains("This Mac starts empty"))
        #expect(question.message.contains("run on unless you tick the box below"))
        #expect(question.message.contains("The sessions on Work and Playground are left running."))
        #expect(question.leftoversChoice == "Also end the 2 sessions older Hangars left running")
    }

    @Test func withNothingLeftBehindNoBoxIsOffered() {
        let question = CloseConfirmation(target: .everything(otherMachines: [], leftovers: 0), processNames: [])

        #expect(question.message.hasPrefix("No program runs in this Mac's tabs."))
        #expect(!question.message.contains("left running"))
        #expect(!question.message.contains("tick the box"))
        #expect(question.leftoversChoice == nil)
    }
}
