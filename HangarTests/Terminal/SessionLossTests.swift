//
//  SessionLossTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// The losses of a session on another machine as values: what each is worded as, which
/// of them say that a session is gone, and which leave one that closing the tab has
/// ended. No view and no session is made here: how a loss is shown in a tab's terminal
/// is in `RelayedShellLossTests`.
@Suite(.serialized)
@MainActor
struct SessionLossTests {
    /// What is about a session on another machine: the machine that was not reached
    /// comes with what ssh said and with where to log in, and the program that is
    /// missing or too old with where to read what to do.
    @Test(arguments: [
        (
            SessionLaunchError.hostNotReached(reason: "ssh: connect to host 192.0.2.1 port 22: Operation timed out"),
            "The machine was not reached (ssh: connect to host 192.0.2.1 port 22: Operation timed out). If ssh has to ask"
        ),
        (.hostNotReached(reason: "Host key verification failed."), "choose Log In… on the machine in the sidebar."),
        (.hostNotReached(reason: ""), "The machine was not reached. If ssh has to ask"),
        (.toolMissing, "hangar-session was not found on the machine."),
        (.toolMissing, "docs/hangar-session-on-linux.md"),
        (.toolNotRunnable, "hangar-session on the machine cannot be run there."),
        (.toolTooOld, "hangar-session on the machine is older than this Hangar needs."),
        (.toolTooOld, "docs/hangar-session-on-linux.md"),
        (.remoteFailed(command: "start", status: 71), "On the machine, hangar-session start ended with status 71."),
    ])
    func whyASessionOnAnotherMachineCouldNotBeStartedOrReachedIsSaid(error: SessionLaunchError, words: String) {
        let notStarted = SessionLoss.couldNotStart(error).message(onThisMac: false)
        let notReached = SessionLoss.couldNotReach(error).message(onThisMac: false)

        #expect(notStarted.hasPrefix("This tab's session could not be started: "))
        #expect(notStarted.contains(words))
        #expect(notStarted.hasSuffix("Choose Reconnect Tab to try again."))

        #expect(notReached.hasPrefix("This tab's session could not be reached: "))
        #expect(notReached.contains(words))
        #expect(notReached.hasSuffix("If it was running, it still is. Choose Reconnect Tab to try again."))
    }

    /// A failure on this Mac is not one that trying again helps with.
    @Test func sessionOnThisMacThatCouldNotBeStartedDoesNotOfferToTryAgain() {
        #expect(!SessionLoss.couldNotStart(.timedOut).message(onThisMac: true).contains("Reconnect"))
        #expect(!SessionLaunchError.timedOut.isAboutAnotherMachine)
        #expect(SessionLaunchError.toolMissing.isAboutAnotherMachine)
    }

    @Test func wordsOfASessionThatIsOutOfReachSayThatItRunsOn() {
        #expect(SessionLoss.connectionLost.message(onThisMac: false)
            == "The connection to this tab's machine was lost. Its session keeps running there. Choose Reconnect Tab to connect again.")
        #expect(SessionLoss.noAnswer.message(onThisMac: false)
            == "This tab's session does not answer. It is left running. Choose Reconnect Tab to try again.")
    }

    /// A tab on this Mac cannot be tried again: the menu has that command for a tab
    /// on another machine alone. What the person can do there is close the tab,
    /// which ends the session.
    @Test func sessionOnThisMacThatDoesNotAnswerIsNotOfferedACommandItDoesNotHave() {
        #expect(SessionLoss.noAnswer.message(onThisMac: true) == "This tab's session does not answer. Closing the tab ends it.")
        #expect(SessionLoss.noAnswer.leavesASessionNobodyCanSpeakTo)
    }

    /// Every other loss is worded the same wherever the session is.
    @Test func otherLossesAreWordedTheSameOnEitherSide() {
        let losses: [SessionLoss] = [
            .sessionEnded, .unreachable, .protocolError, .replaced, .otherVersion, .connectionLost,
            .couldNotStart(.missingExecutable), .couldNotStart(.toolMissing), .couldNotReach(.hostNotReached(reason: "x")),
        ]

        #expect(losses.map { $0.message(onThisMac: true) } == losses.map { $0.message(onThisMac: false) })
    }

    /// A session on another machine that is out of reach runs on there: closing its
    /// tab has that machine asked to end it, since the tab cannot.
    @Test func sessionThatIsOutOfReachIsOneClosingItsTabTriesToEnd() {
        #expect(SessionLoss.connectionLost.leavesASessionNobodyCanSpeakTo)
        #expect(SessionLoss.noAnswer.leavesASessionNobodyCanSpeakTo)
        #expect(SessionLoss.couldNotReach(.hostNotReached(reason: "")).leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.couldNotStart(.hostNotReached(reason: "")).leavesASessionNobodyCanSpeakTo)
    }

    /// Only two losses say that a session is gone, and so let a new one take its
    /// place at a launch. A machine that was not reached says nothing about its
    /// sessions, and neither does a connection that was lost.
    @Test func onlyAMachineThatAnsweredSaysThatASessionIsGone() {
        let gone: [SessionLoss] = [.unreachable, .sessionEnded]
        let notKnownToBeGone: [SessionLoss] = [
            .couldNotStart(.toolMissing),
            .couldNotReach(.hostNotReached(reason: "")),
            .couldNotReach(.toolMissing),
            .couldNotReach(.toolTooOld),
            .connectionLost,
            .noAnswer,
            .protocolError,
            .replaced,
            .otherVersion,
        ]

        #expect(gone.filter(\.saysTheSessionIsGone) == gone)
        #expect(notKnownToBeGone.filter(\.saysTheSessionIsGone) == [])
    }
}
