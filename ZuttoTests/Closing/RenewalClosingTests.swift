//
//  RenewalClosingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// The question before "Restart Sessions From Before the Update…" as the closing has
/// it: asked whatever runs, handed back on a yes, dropped by the Mac's own shutdown,
/// and worded part by part.
struct RenewalClosingTests {
    private let target = CloseTarget.renewal(tabs: [tabID(1), tabID(2), tabID(3)], others: true, resumesClaude: true, programs: [])

    @Test func theRenewalIsAskedAboutAlsoWhenNothingRuns() {
        var closing = ClosingState()
        let question = CloseConfirmation(target: target, processNames: [])

        expect(.runningProcessesChecked(target: target, processNames: []), on: &closing, effects: [.ask(question)]) {
            $0.confirmation = question
        }
    }

    @Test func aYesHandsTheRenewalBack() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: ["sleep"]))

        expect(.confirmed, on: &closing, toClose: target) {
            $0.confirmation = nil
        }
    }

    @Test func aRequestToQuitWhileItIsAskedIsAnsweredNo() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: []))

        expect(.quitRequested(isSystemShutdown: false), on: &closing, effects: [.answerQuit(false)])
    }

    @Test func theMacsOwnShutdownWithdrawsTheQuestion() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: target, processNames: []))

        expect(.quitRequested(isSystemShutdown: true), on: &closing, effects: [.withdrawQuestion, .answerQuit(true)]) {
            $0.confirmation = nil
            $0.isQuitting = true
        }
    }

    @Test func theQuestionSaysHowManyTabsWhatRunsWhatComesBackAndWhatIsLeft() {
        let question = CloseConfirmation(target: target, processNames: ["sleep", "cat"])

        #expect(question.title == "Restart These Sessions?")
        #expect(question.confirmTitle == "Restart")
        #expect(question.leftoversChoice == nil)
        #expect(question.message == [
            "3 tabs on this Mac still run on the Zutto Agent from before an update.",
            "Programs run in 2 of them, and end: sleep and cat.",
            "Each gets a new shell in its folder, started by the Zutto Agent that runs now. What is on their screens is lost.",
            "Claude Code is brought back in the tabs that ran it; what it was in the middle of is not.",
            "This Mac's other tabs are left as they are.",
        ].joined(separator: " "))
    }

    @Test func oneTabWithNothingRunningTheSettingOffAndNoOtherTabs() {
        let question = CloseConfirmation(target: .renewal(tabs: [tabID(1)], others: false, resumesClaude: false, programs: []), processNames: [])

        #expect(question.message == [
            "One tab on this Mac still runs on the Zutto Agent from before an update.",
            "No program runs in it.",
            "It gets a new shell in its folder, started by the Zutto Agent that runs now. What is on its screen is lost.",
            "Claude Code is not brought back: tab-restore-claude-code-session is off.",
        ].joined(separator: " "))
    }

    /// The question names the programs that come back, as the config lists them:
    /// the window does not know which tab ran one. The sentence stands after what
    /// is said of Claude Code, and before what is left.
    @Test func theRenewalsQuestionNamesTheProgramsThatComeBack() {
        let several = CloseConfirmation(
            target: .renewal(tabs: [tabID(1), tabID(2)], others: true, resumesClaude: true, programs: ["lazygit", "btop", "tui.py"]),
            processNames: ["lazygit"]
        )

        #expect(several.message == [
            "2 tabs on this Mac still run on the Zutto Agent from before an update.",
            "A program runs in one of them, and ends: lazygit.",
            "Each gets a new shell in its folder, started by the Zutto Agent that runs now. What is on their screens is lost.",
            "Claude Code is brought back in the tabs that ran it; what it was in the middle of is not.",
            "lazygit, btop, and tui.py are started again in the tabs that ran them, with the arguments they had.",
            "This Mac's other tabs are left as they are.",
        ].joined(separator: " "))

        let one = CloseConfirmation(target: .renewal(tabs: [tabID(1)], others: false, resumesClaude: false, programs: ["lazygit"]), processNames: [])

        #expect(one.message.hasSuffix("tab-restore-claude-code-session is off. lazygit is started again in the tabs that ran it, with the arguments it had."))
    }

    @Test func theRenewalsQuestionSaysNothingOfProgramsWithAnEmptyList() {
        let question = CloseConfirmation(target: .renewal(tabs: [tabID(1)], others: false, resumesClaude: true, programs: []), processNames: [])

        #expect(!question.message.contains("started again"))
        #expect(question.message.hasSuffix("what it was in the middle of is not."))
    }

    @Test(arguments: [
        (1, ["sleep"], "A program runs in it, and ends: sleep."),
        (2, ["sleep"], "A program runs in one of them, and ends: sleep."),
        (2, [], "No program runs in them."),
    ])
    func whatRunsIsSaidForOneTabAndForSeveral(tabs: Int, processNames: [String], said: String) {
        let question = CloseConfirmation(target: .renewal(tabs: (1...tabs).map { tabID($0) }, others: false, resumesClaude: true, programs: []), processNames: processNames)

        #expect(question.message.contains(said))
    }
}
