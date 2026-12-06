//
//  ClosingReducerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Closing the window and what is in it, and quitting: what is asked first, the one
/// question that is open at a time, and what is handed back to the window to close.
struct ClosingReducerTests {
    private let question = CloseConfirmation(target: .tab(tabID(1)), processNames: ["claude"])
    private let quitQuestion = CloseConfirmation(target: .app, processNames: ["claude"])

    // MARK: Requests

    @Test func requestToCloseTheWindowAsksTheAppToQuit() {
        var closing = ClosingState()

        expect(.windowCloseRequested, on: &closing, effects: [.quit])
    }

    @Test func requestToCloseTheWindowOfAnAppThatIsQuittingAsksNothing() {
        var closing = ClosingState(isQuitting: true)

        expect(.windowCloseRequested, on: &closing)
    }

    @Test func requestToQuitAsksWhatRunsInEveryTab() {
        var closing = ClosingState()

        expect(
            .quitRequested(isSystemShutdown: false),
            on: &closing,
            tabs: [tabID(1), tabID(2, 1)],
            effects: [.checkRunningProcesses(.app, tabs: [tabID(1), tabID(2, 1)])]
        )
    }

    @Test func systemShutdownQuitsWithoutAQuestionAndTakesAnOpenOneAway() {
        var closing = ClosingState(confirmation: question)

        expect(.quitRequested(isSystemShutdown: true), on: &closing, effects: [.withdrawQuestion, .answerQuit(true)]) {
            $0 = ClosingState(isQuitting: true)
        }
    }

    @Test func requestToCloseATargetAsksWhatRunsInItsTabs() {
        let effects = askBeforeClosing(.workspace(2), tabs: [tabID(2, 1)], closing: ClosingState())

        #expect(effects == [.checkRunningProcesses(.workspace(2), tabs: [tabID(2, 1)])])
    }

    // MARK: One question at a time

    @Test func requestToCloseTheWindowWhileAQuestionIsOpenIsIgnored() {
        var closing = ClosingState(confirmation: question)

        expect(.windowCloseRequested, on: &closing, tabs: [tabID(1)])
    }

    @Test func requestToQuitWhileAnotherQuestionIsOpenIsIgnoredAndTheAppCarriesOn() {
        var closing = ClosingState(confirmation: question)

        expect(.quitRequested(isSystemShutdown: false), on: &closing, tabs: [tabID(1)], effects: [.answerQuit(false)])
    }

    @Test func requestToQuitWhileThePersonIsAskedAboutQuittingWaitsForThatAnswer() {
        var closing = ClosingState(confirmation: quitQuestion)

        expect(.quitRequested(isSystemShutdown: false), on: &closing, tabs: [tabID(1)])
    }

    @Test func requestToQuitOnceTheAppIsQuittingIsAnsweredYes() {
        var closing = ClosingState(isQuitting: true)

        expect(.quitRequested(isSystemShutdown: false), on: &closing, effects: [.answerQuit(true)])
    }

    @Test func requestToCloseATargetWhileAQuestionIsOpenIsIgnored() {
        let closing = ClosingState(confirmation: question)

        #expect(askBeforeClosing(.workspace(2), tabs: [tabID(2, 1)], closing: closing).isEmpty)
    }

    @Test func answerAboutWhatRunsWhileAQuestionIsOpenIsDropped() {
        var closing = ClosingState(confirmation: question)

        expect(.runningProcessesChecked(target: .workspace(2), processNames: []), on: &closing)
    }

    @Test func answerAboutTheAppThatIsDroppedStillTellsTheAppToCarryOn() {
        var closing = ClosingState(confirmation: question)

        expect(.runningProcessesChecked(target: .app, processNames: []), on: &closing, effects: [.answerQuit(false)])
    }

    // MARK: The answer about what runs

    @Test func targetWithNothingRunningIsHandedBackToBeClosed() {
        var closing = ClosingState()

        expect(.runningProcessesChecked(target: .tab(tabID(1)), processNames: []), on: &closing, toClose: .tab(tabID(1)))
    }

    @Test func targetWithSomethingRunningIsAskedAbout() {
        var closing = ClosingState()

        expect(
            .runningProcessesChecked(target: .tab(tabID(1)), processNames: ["claude"]),
            on: &closing,
            effects: [.ask(question)]
        ) {
            $0.confirmation = question
        }
    }

    @Test func appWithNothingRunningIsOnItsWayOutAndIsToldSo() {
        var closing = ClosingState()

        // Nothing is handed back: the app quits itself.
        expect(.runningProcessesChecked(target: .app, processNames: []), on: &closing, effects: [.answerQuit(true)]) {
            $0.isQuitting = true
        }
    }

    // MARK: The person's answer

    @Test func confirmingHandsBackWhatTheQuestionWasAbout() {
        var closing = ClosingState(confirmation: question)

        expect(.confirmed, on: &closing, toClose: .tab(tabID(1))) {
            $0.confirmation = nil
        }
    }

    @Test func cancellingOnlyPutsTheQuestionAway() {
        var closing = ClosingState(confirmation: question)

        expect(.cancelled, on: &closing) {
            $0.confirmation = nil
        }
    }

    @Test func confirmingTheQuitQuestionTellsTheAppToQuit() {
        var closing = ClosingState(confirmation: quitQuestion)

        expect(.confirmed, on: &closing, effects: [.answerQuit(true)]) {
            $0 = ClosingState(isQuitting: true)
        }
    }

    @Test func cancellingTheQuitQuestionTellsTheAppToCarryOn() {
        var closing = ClosingState(confirmation: quitQuestion)

        expect(.cancelled, on: &closing, effects: [.answerQuit(false)]) {
            $0.confirmation = nil
        }
    }

    @Test(arguments: [ClosingAction.confirmed, .cancelled])
    func answerWithoutAQuestionDoesNothing(action: ClosingAction) {
        var closing = ClosingState()

        expect(action, on: &closing)
    }

    // MARK: What a question is about goes away

    @Test func questionAboutATabThatIsGoneIsWithdrawn() {
        var closing = ClosingState(confirmation: question)

        let effects = withdrawQuestion(aboutWhatIsGoneFrom: [.sample(tabs: [2], selected: 2)], closing: &closing)

        #expect(effects == [.withdrawQuestion])
        #expect(closing == ClosingState())
    }

    @Test func questionAboutATabThatIsStillThereStays() {
        var closing = ClosingState(confirmation: question)

        let effects = withdrawQuestion(aboutWhatIsGoneFrom: [.sample(tabs: [1, 2], selected: 2)], closing: &closing)

        #expect(effects.isEmpty)
        #expect(closing.confirmation == question)
    }

    @Test func questionAboutSeveralTabsStaysWhileOneOfThemIsLeft() {
        let several = CloseConfirmation(target: .tabs([tabID(2), tabID(3)], keeping: tabID(1)), processNames: ["vim"])
        var closing = ClosingState(confirmation: several)

        #expect(withdrawQuestion(aboutWhatIsGoneFrom: [.sample(tabs: [1, 3], selected: 1)], closing: &closing).isEmpty)
        #expect(withdrawQuestion(aboutWhatIsGoneFrom: [.sample(tabs: [1], selected: 1)], closing: &closing) == [.withdrawQuestion])
        #expect(closing.confirmation == nil)
    }

    @Test func questionAboutAWorkspaceThatIsGoneIsWithdrawn() {
        var closing = ClosingState(confirmation: CloseConfirmation(target: .workspace(2), processNames: ["vim"]))

        #expect(withdrawQuestion(aboutWhatIsGoneFrom: [.sample(id: 1), .sample(id: 2)], closing: &closing).isEmpty)
        #expect(withdrawQuestion(aboutWhatIsGoneFrom: [.sample(id: 1)], closing: &closing) == [.withdrawQuestion])
    }

    @Test func questionAboutQuittingIsNeverWithdrawnForWhatIsGone() {
        var closing = ClosingState(confirmation: quitQuestion)

        #expect(withdrawQuestion(aboutWhatIsGoneFrom: [], closing: &closing).isEmpty)
        #expect(closing.confirmation == quitQuestion)
    }
}
