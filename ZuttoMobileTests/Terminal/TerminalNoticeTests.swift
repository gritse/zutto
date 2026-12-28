//
//  TerminalNoticeTests.swift
//  ZuttoMobileTests
//

import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// What is said over a terminal, and the button that goes with it.
@MainActor
struct TerminalNoticeTests {
    @Test func nothingIsSaidOverATerminalThatCanBeUsedNorOfATabThatIsGone() {
        #expect(TerminalNotice(nil) == nil)
        #expect(TerminalNotice(.gone) == nil)
    }

    @Test func whatPassesByItselfHasASpinnerAndNoButton() {
        for cover in [TerminalCover.opening(isSlow: false), .reconnecting(nil)] {
            let notice = TerminalNotice(cover)

            #expect(notice?.isWaiting == true)
            #expect(notice?.action == nil)
        }
    }

    @Test func openingThatTakesLongCanBeTriedAgain() {
        #expect(TerminalNotice(.opening(isSlow: true))?.action == .tryAgain)
    }

    @Test func aMachineInTroubleSaysWhyAndCanBeTriedAgain() {
        let trouble = Trouble(.noAnswer)
        let notice = TerminalNotice(.reconnecting(trouble))

        #expect(notice?.text == trouble.explanation)
        #expect(notice?.action == .tryAgain)
        #expect(notice?.isWaiting == false)
    }

    /// Asking a newer Zutto again cannot help.
    @Test func aMachineThatIsNewerThanThisAppIsNotTriedAgain() {
        let trouble = Trouble(.thisAppTooOld)
        let notice = TerminalNotice(.reconnecting(trouble))

        #expect(notice?.text == trouble.explanation)
        #expect(notice?.action == nil)
    }

    @Test func aTabThatAnotherZuttoShowsCanBeShownHere() {
        #expect(TerminalNotice(.shownElsewhere)?.action == .showHere)
    }

    @Test func aSessionThatEndedSaysWhyAndCanBeStartedAgain() {
        let ending = WorkspaceTab.Ending.shellEnded
        let notice = TerminalNotice(.ended(ending))

        #expect(notice?.text == ending.explanation)
        #expect(notice?.action == .startAgain)
    }

    @Test func aFailureSaysWhyAndHasAButtonOnlyWhereThatCanHelp() {
        for kind in TerminalFailure.Kind.allCases {
            let failure = TerminalFailure(kind)
            let notice = TerminalNotice(.failed(failure))

            #expect(notice?.text == failure.explanation)
            #expect(notice?.action == (failure.canTryAgain ? .tryAgain : nil), "\(kind)")
        }
    }
}
