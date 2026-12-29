//
//  SessionAttachmentTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// The rules of an open tab, as tables: each function in every phase, with the whole
/// value afterwards and everything it asks for.
struct SessionAttachmentTests {
    /// How often a tab tries again in these tests: the two numbers differ, so that a
    /// row tells which one a rule reads.
    private static let limits = SessionAttachmentTries(notListening: 5, withoutAnswer: 2)

    /// A value in a phase that has tried three times, so that a count that begins
    /// anew, and one that is kept, both show.
    private static func value(_ phase: SessionAttachmentPhase, tries: Int = 3) -> SessionAttachment {
        SessionAttachment(phase: phase, tries: tries)
    }

    /// Every phase, `lost` as taken by another Zutto and as ended, `reconnecting`
    /// with a view and without.
    private static let phases: [SessionAttachmentPhase] = [
        .unattached, .rejoining, .attached, .detached,
        .reconnecting(hasView: true), .reconnecting(hasView: false),
        .lost(.replaced), .lost(.sessionEnded),
    ]

    private static let losses: [SessionLoss] = [
        .couldNotStart(.timedOut), .couldNotReach(.hostNotReached(reason: "no route")), .connectionLost, .noAnswer,
        .unreachable, .sessionEnded, .protocolError, .replaced, .olderVersion, .otherVersion,
    ]

    /// One row of a table: where the value ends, and what it asks for.
    private struct Outcome: Equatable {
        var value: SessionAttachment
        var effects: [SessionAttachmentEffect] = []
    }

    /// A table: the phases a function changes something in, each with its outcome.
    private typealias Table = KeyValuePairs<SessionAttachmentPhase, Outcome>

    /// Checks one function against its table. A phase the table does not name must
    /// be left as it is, with nothing asked.
    private func check(
        _ table: Table,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ happened: (inout SessionAttachment) -> [SessionAttachmentEffect]
    ) {
        for phase in Self.phases {
            let before = Self.value(phase)
            var value = before

            let effects = happened(&value)

            let expected = table.first { $0.key == phase }?.value ?? Outcome(value: before)

            #expect(Outcome(value: value, effects: effects) == expected, "from \(phase)", sourceLocation: sourceLocation)
        }
    }

    // MARK: What the app and the person do

    /// And never takes its session from another Zutto's window.
    @Test func aShownTabThatWaitsAttachesWhenItsSessionRuns() {
        check([.unattached: Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)])]) {
            $0.show(sessionRuns: true)
        }
    }

    @Test func aShownTabWhoseSessionDoesNotRunIsLeftAsItIs() {
        check([:]) { $0.show(sessionRuns: false) }
    }

    /// Wherever it is with its session: only a tab that waits already is left as it
    /// is.
    @Test func aTabPutAwayLetsGoAndWaitsWithItsTriesCountedAnew() {
        let waiting = Outcome(value: Self.value(.unattached, tries: 0), effects: [.letGo])

        check([
            .rejoining: waiting, .attached: waiting, .detached: waiting,
            .reconnecting(hasView: true): waiting, .reconnecting(hasView: false): waiting,
            .lost(.replaced): waiting, .lost(.sessionEnded): waiting,
        ]) {
            $0.putAway()
        }
    }

    @Test func takeBackAttachesATakenTabAtOnceTakingItsSessionBack() {
        check([.lost(.replaced): Outcome(value: Self.value(.rejoining), effects: [.letGo, .attach(takingBack: true)])]) {
            $0.takeBack(attachesNow: true)
        }
    }

    /// Taking back is for one attach: a tab that cannot attach now waits, and the
    /// attach it makes when it is shown keeps another Zutto's window.
    @Test func aTakeBackThatCannotAttachNowTakesNothingBackLater() {
        check([.lost(.replaced): Outcome(value: Self.value(.unattached), effects: [.letGo])]) {
            $0.takeBack(attachesNow: false)
        }

        var value = Self.value(.lost(.replaced))

        _ = value.takeBack(attachesNow: false)

        #expect(value.show(sessionRuns: true) == [.attach(takingBack: false)])
    }

    /// A lost tab counts its tries anew, and one that is attaching counts on.
    @Test func tryingAgainConnectsAnAttachingTabAndPutsALostOneBackToWait() {
        check([
            .rejoining: Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)]),
            .lost(.sessionEnded): Outcome(value: Self.value(.unattached, tries: 0), effects: [.letGo]),
        ]) {
            $0.tryAgain()
        }
    }

    /// Whatever the loss, but for a tab another Zutto took, which is left to its
    /// Take Back.
    @Test func tryingAgainPutsATabBackToWaitAfterAnyLossButATaking() {
        for loss in Self.losses {
            var value = Self.value(.lost(loss))

            let effects = value.tryAgain()

            if loss == .replaced {
                #expect(value == Self.value(.lost(.replaced)))
                #expect(effects.isEmpty)
            } else {
                #expect(value == Self.value(.unattached, tries: 0), "after \(loss)")
                #expect(effects == [.letGo], "after \(loss)")
            }
        }
    }

    @Test func aStartAskedHasAWaitingOrLostTabWaitForItsHolder() {
        check([
            .unattached: Outcome(value: Self.value(.rejoining, tries: 0)),
            .lost(.replaced): Outcome(value: Self.value(.rejoining, tries: 0), effects: [.letGo]),
            .lost(.sessionEnded): Outcome(value: Self.value(.rejoining, tries: 0), effects: [.letGo]),
        ]) {
            $0.startAsked()
        }
    }

    // MARK: What the session and its connection say

    @Test func aPaintedViewAttachesATabButOneThatWaitsForItsMachineOrIsLost() {
        let table: KeyValuePairs<SessionAttachmentPhase, SessionAttachment> = [
            .unattached: Self.value(.attached, tries: 0),
            .rejoining: Self.value(.attached, tries: 0),
            .attached: Self.value(.attached, tries: 0),
            .detached: Self.value(.attached, tries: 0),
            .reconnecting(hasView: true): Self.value(.reconnecting(hasView: true), tries: 0),
            .reconnecting(hasView: false): Self.value(.reconnecting(hasView: true), tries: 0),
            .lost(.replaced): Self.value(.lost(.replaced), tries: 0),
            .lost(.sessionEnded): Self.value(.lost(.sessionEnded), tries: 0),
        ]

        for phase in Self.phases {
            var value = Self.value(phase)

            value.attached()

            #expect(value == table.first { $0.key == phase }?.value, "from \(phase)")
        }
    }

    /// What is no loss, by phase, loss and where the session is. Everything the
    /// table does not name is the loss of the session, said as it came.
    private static func exception(from phase: SessionAttachmentPhase, to loss: SessionLoss, onAnotherMachine: Bool, tries: Int) -> Outcome? {
        if onAnotherMachine {
            switch (phase, loss) {
            case (.reconnecting, _):
                return Outcome(value: value(phase, tries: tries))

            case (.attached, .connectionLost):
                return Outcome(value: value(.reconnecting(hasView: true), tries: tries), effects: [.refuseTyping, .attachLater])

            case (.detached, .connectionLost):
                return Outcome(value: value(.unattached, tries: tries), effects: [.letGo])

            case (.rejoining, .connectionLost), (.rejoining, .couldNotReach):
                if tries < limits.notListening {
                    return Outcome(value: value(.reconnecting(hasView: false), tries: tries + 1), effects: [.attachLater])
                }

            default:
                break
            }
        }

        switch (phase, loss) {
        case (.rejoining, .unreachable) where tries < limits.notListening, (.rejoining, .noAnswer) where tries < limits.withoutAnswer:
            return Outcome(value: value(.rejoining, tries: tries + 1), effects: [.letGo, .attachLater])

        default:
            return nil
        }
    }

    /// Every phase with every loss, on this machine and on another, below each limit
    /// of tries, at it and above it: at a limit the next attach that fails is the
    /// loss.
    @Test(arguments: [false, true], [0, 1, 2, 4, 5, 6])
    func aLostConnectionIsWaitedOutTriedAgainOrSaid(onAnotherMachine: Bool, tries: Int) {
        for phase in Self.phases {
            for loss in Self.losses {
                var value = Self.value(phase, tries: tries)

                let effects = value.lost(loss, onAnotherMachine: onAnotherMachine, tries: Self.limits)
                let expected = Self.exception(from: phase, to: loss, onAnotherMachine: onAnotherMachine, tries: tries)
                    ?? Outcome(value: Self.value(.lost(loss), tries: tries))

                #expect(Outcome(value: value, effects: effects) == expected, "\(phase) lost to \(loss)")
            }
        }
    }

    /// The rows that matter most, written out: a session that does not answer is
    /// tried as often as the app says for that, and a holder that does not listen
    /// yet as often as it says for that.
    @Test func theTwoLimitsOfTriesAreReadEachForItsOwnLoss() {
        var silent = Self.value(.rejoining, tries: 2)
        var notListening = Self.value(.rejoining, tries: 2)

        #expect(silent.lost(.noAnswer, onAnotherMachine: true, tries: Self.limits).isEmpty)
        #expect(silent == Self.value(.lost(.noAnswer), tries: 2))

        #expect(notListening.lost(.unreachable, onAnotherMachine: true, tries: Self.limits) == [.letGo, .attachLater])
        #expect(notListening == Self.value(.rejoining, tries: 3))
    }

    @Test func aWaitThatIsOverAttachesATabThatWaitedForItsReachedMachine() {
        let attaching = Outcome(value: Self.value(.rejoining), effects: [.letGo, .attach(takingBack: false)])

        check([
            .reconnecting(hasView: true): attaching,
            .reconnecting(hasView: false): attaching,
            .rejoining: Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)]),
        ]) {
            $0.attachDue(machineIsReached: true, sessionRuns: true)
        }
    }

    @Test func aWaitThatIsOverLeavesATabWhoseSessionEndedToBeShown() {
        let waiting = Outcome(value: Self.value(.unattached), effects: [.letGo])

        check([
            .reconnecting(hasView: true): waiting,
            .reconnecting(hasView: false): waiting,
            .rejoining: Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)]),
        ]) {
            $0.attachDue(machineIsReached: true, sessionRuns: false)
        }
    }

    @Test(arguments: [false, true])
    func aWaitThatIsOverLeavesATabWaitingForAMachineThatIsNotReached(sessionRuns: Bool) {
        check([.rejoining: Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)])]) {
            $0.attachDue(machineIsReached: false, sessionRuns: sessionRuns)
        }
    }

    // MARK: What the machine and its agent say

    @Test func aMachineThatWentAwayHasAnAttachedTabWaitAndRefuseTyping() {
        check([.attached: Outcome(value: Self.value(.reconnecting(hasView: true)), effects: [.refuseTyping])]) {
            $0.machineWentAway()
        }
    }

    /// As one that went away, and it keeps its connection.
    @Test func aSuspectedMachineHasAnAttachedTabWaitAndEveryOtherIsLeftAlone() {
        for phase in Self.phases {
            var value = Self.value(phase)

            let effects = value.machineIsSuspected()

            #expect(effects == (phase == .attached ? [.refuseTyping] : []), "from \(phase)")
            #expect(value.phase == (phase == .attached ? .reconnecting(hasView: true) : phase), "from \(phase)")
            #expect(value.keepsConnection == (phase == .attached), "from \(phase)")
            #expect(value.tries == 3, "from \(phase)")
        }
    }

    /// The machine was only suspected to be gone: a tab whose connection never ended is
    /// as it was, with its tries as they were and no new view.
    @Test func aTabGoesOnWithItsConnectionWhenItsMachineWasThereAllAlong() {
        var value = Self.value(.attached)

        #expect(value.machineIsSuspected() == [.refuseTyping])
        #expect(value.keepsConnection)
        #expect(value.machineWasThere(sessionRuns: true) == [.takeTyping])
        #expect(value == Self.value(.attached))
    }

    /// A view its session paints it meanwhile changes nothing of that.
    @Test func aTabPaintedWhileItsMachineIsSuspectedGoesOnToo() {
        var value = Self.value(.attached)

        _ = value.machineIsSuspected()
        value.attached()

        #expect(value.machineWasThere(sessionRuns: true) == [.takeTyping])
        #expect(value.phase == .attached)
    }

    /// Its connection ended meanwhile, or had before: only an attach brings it back, and
    /// one whose session ended waits to be shown. Every other tab is left alone.
    @Test func aTabWithoutItsConnectionAttachesAnewWhenItsMachineWasThere() {
        var value = Self.value(.attached)

        _ = value.machineIsSuspected()

        #expect(value.lost(.connectionLost, onAnotherMachine: true, tries: Self.limits) == [])
        #expect(!value.keepsConnection)
        #expect(value.machineWasThere(sessionRuns: true) == [.letGo, .attach(takingBack: false)])

        let attaching = Outcome(value: Self.value(.rejoining, tries: 0), effects: [.letGo, .attach(takingBack: false)])
        let waiting = Outcome(value: Self.value(.unattached, tries: 0), effects: [.letGo])

        check([.reconnecting(hasView: true): attaching, .reconnecting(hasView: false): attaching]) {
            $0.machineWasThere(sessionRuns: true)
        }

        check([.reconnecting(hasView: true): waiting, .reconnecting(hasView: false): waiting]) {
            $0.machineWasThere(sessionRuns: false)
        }
    }

    @Test func aMachineThatIsBackAttachesTheTabsThatWaitedWithTheirTriesCountedAnew() {
        let attaching = Outcome(value: Self.value(.rejoining, tries: 0), effects: [.letGo, .attach(takingBack: false)])

        check([.reconnecting(hasView: true): attaching, .reconnecting(hasView: false): attaching]) {
            $0.machineIsBack(sessionRuns: true)
        }
    }

    @Test func aMachineThatIsBackLeavesATabWhoseSessionEndedToBeShown() {
        let waiting = Outcome(value: Self.value(.unattached, tries: 0), effects: [.letGo])

        check([.reconnecting(hasView: true): waiting, .reconnecting(hasView: false): waiting]) {
            $0.machineIsBack(sessionRuns: false)
        }
    }

    @Test func aHolderThatWasStartedAttachesATabThatWaits() {
        let attaching = Outcome(value: Self.value(.rejoining), effects: [.attach(takingBack: false)])

        check([.unattached: attaching, .rejoining: attaching]) { $0.started() }
    }

    /// With the tries it had: a refusal spends none.
    @Test func aStartThatWasRefusedIsALoss() {
        let lost = Outcome(value: Self.value(.lost(.unreachable)))

        check([.unattached: lost, .rejoining: lost]) {
            $0.startRefused()

            return []
        }
    }

    @Test func aRestartedSessionPutsATabThatLostItBackToWait() {
        check([.lost(.sessionEnded): Outcome(value: Self.value(.unattached, tries: 0), effects: [.letGo])]) {
            $0.restarted()
        }
    }

    @Test func aSessionShownElsewhereIsLeftToTheOtherZuttoByATabThatWaits() {
        let taken = Outcome(value: Self.value(.lost(.replaced)), effects: [.letGo])

        check([.reconnecting(hasView: true): taken, .reconnecting(hasView: false): taken]) {
            $0.shownElsewhere()
        }
    }

    @Test func aSessionNobodyShowsFreesATakenTab() {
        check([.lost(.replaced): Outcome(value: Self.value(.unattached), effects: [.letGo])]) {
            $0.unshown()
        }
    }

    // MARK: What the Mac hands in

    @Test func theMacTriesTwentyTimesWhateverKeptATabFromAttaching() {
        #expect(TabRelay.tries == SessionAttachmentTries(notListening: 20, withoutAnswer: 20))
    }
}
