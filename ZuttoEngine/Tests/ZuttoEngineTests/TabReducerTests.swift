//
//  TabReducerTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoClient
@testable import ZuttoEngine

/// The open tab's reducer: each action on a whole state, with every effect. The
/// rules of where a tab is with its session are the shared library's, and have their
/// own table there; these are about what is the phone's: which tab is open, by the
/// surfaces in sight, the number of each attach, the picture, and what is in doubt.
@Suite
struct TabReducerTests {
    private static let machine = Bench.machineID(1)
    private static let one = WorkspaceTab.ID(machine: machine, session: "00000000-0000-4000-8000-0000000000A1")
    private static let other = WorkspaceTab.ID(machine: machine, session: "00000000-0000-4000-8000-0000000000A2")

    /// A tab whose session runs on a machine that is connected, with the app in front.
    private static var ready: TabFacts {
        var facts = TabFacts()

        facts.isThere = true
        facts.isMachineListed = true
        facts.isListKnown = true
        facts.isListed = true
        facts.sessionRuns = true
        facts.isMachineReached = true
        facts.canBeAsked = true
        facts.isLinkSure = true
        facts.isConnected = true
        facts.socket = "/tmp/zutto/one"
        facts.zutto = "this phone"

        return facts
    }

    /// The attach of a number, as the reducer asks for it.
    private static func attach(_ number: Int, of tab: WorkspaceTab.ID = one, takingBack: Bool = false, surface: Int = 1) -> TabAttach {
        TabAttach(number: number, tab: tab, socket: "/tmp/zutto/one", system: .linux, zutto: "this phone", takingBack: takingBack, surface: surface)
    }

    /// A state with one surface in sight and its tab open, in a phase.
    private static func open(_ phase: SessionAttachmentPhase = .unattached, attach: Int? = nil, picture: Bool = false, attaches: Int = 0) -> TabState {
        var tab = TabState()
        var open = OpenTab(one)

        open.attachment = SessionAttachment(phase: phase)
        open.attach = attach
        open.hasPicture = picture
        tab.surfaces = [TabSurface(id: 1, tab: one)]
        tab.open = open
        tab.attaches = attaches

        return tab
    }

    /// Applies one action and compares the whole state and every effect.
    private func expect(
        _ action: TabAction,
        on tab: inout TabState,
        facts: TabFacts = TabReducerTests.ready,
        effects expected: [TabEffect] = [],
        machineToTry: Machine.ID? = nil,
        sessionToStart: WorkspaceTab.ID? = nil,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ change: (inout TabState) -> Void = { _ in }
    ) {
        var wanted = tab

        change(&wanted)

        let result = tabReduce(tab: &tab, action: action) { _ in facts }

        #expect(tab == wanted, sourceLocation: sourceLocation)
        #expect(result.effects == expected, sourceLocation: sourceLocation)
        #expect(result.machineToTry == machineToTry, sourceLocation: sourceLocation)
        #expect(result.sessionToStart == sessionToStart, sourceLocation: sourceLocation)
    }

    // MARK: The surfaces

    @Test func aSurfaceThatComesIntoSightOpensItsTab() {
        var tab = TabState()

        expect(.surfaceAppeared(1, Self.one), on: &tab) {
            $0.surfaces = [TabSurface(id: 1, tab: Self.one)]
            $0.open = OpenTab(Self.one)
        }
    }

    @Test func aTabThatIsShownAttachesWithANumberOfItsOwn() {
        var tab = Self.open(attaches: 4)

        let effects = tab.show(Self.ready)

        var wanted = Self.open(.rejoining, attach: 5, attaches: 5)

        wanted.open?.attachment = SessionAttachment(phase: .rejoining)

        #expect(tab == wanted)
        #expect(effects == [.attach(Self.attach(5)), .slowLater(attach: 5)])

        // Shown again, it does nothing: never a second client.
        #expect(tab.show(Self.ready).isEmpty)
        #expect(tab == wanted)
    }

    @Test(arguments: [
        ["isThere"], ["sessionRuns"], ["isMachineReached"],
    ])
    func aTabDoesNotAttachWhileItCannot(missing: [String]) {
        var facts = Self.ready

        facts.isThere = !missing.contains("isThere")
        facts.sessionRuns = !missing.contains("sessionRuns")
        facts.isMachineReached = !missing.contains("isMachineReached")

        var tab = Self.open()
        let before = tab

        #expect(tab.show(facts).isEmpty)
        #expect(tab == before)
    }

    @Test func aSurfaceThatDidAppearAgainCountsOnce() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.surfaceAppeared(1, Self.one), on: &tab)
    }

    @Test func theLastSurfaceThatGoesPutsItsTabAwayATurnLater() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.surfaceDisappeared(1), on: &tab, effects: [.putAwaySoon]) {
            $0.surfaces = []
        }

        expect(.putAwayDue, on: &tab, effects: [.letGo(attach: 1), .dropPicture]) {
            $0.open = nil
        }
    }

    @Test func aSurfaceThatWasNotInSightGoesWithoutAWord() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.surfaceDisappeared(7), on: &tab)
    }

    /// One surface pushed over another for the same tab: the one below goes, the one
    /// above comes in the same turn, and the tab keeps its connection.
    @Test func aSecondSurfaceForOneTabTakesTheTerminalAndNothingIsAttachedTwice() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.surfaceDisappeared(1), on: &tab, effects: [.putAwaySoon]) {
            $0.surfaces = []
        }

        expect(.surfaceAppeared(2, Self.one), on: &tab, effects: [.move(toSurface: 2)]) {
            $0.surfaces = [TabSurface(id: 2, tab: Self.one)]
        }

        expect(.putAwayDue, on: &tab)

        // Popped, the one below is in sight again and has the terminal.
        expect(.surfaceDisappeared(2), on: &tab, effects: [.putAwaySoon]) {
            $0.surfaces = []
        }

        expect(.surfaceAppeared(1, Self.one), on: &tab, effects: [.move(toSurface: 1)]) {
            $0.surfaces = [TabSurface(id: 1, tab: Self.one)]
        }
    }

    /// Two surfaces of one tab in sight at once, as side by side: the one that came
    /// last has the terminal, and when it goes the other has it again.
    @Test func ofTwoSurfacesInSightTheLastHasTheTerminal() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.surfaceAppeared(2, Self.one), on: &tab, effects: [.move(toSurface: 2)]) {
            $0.surfaces.append(TabSurface(id: 2, tab: Self.one))
        }

        expect(.surfaceDisappeared(2), on: &tab, effects: [.move(toSurface: 1)]) {
            $0.surfaces = [TabSurface(id: 1, tab: Self.one)]
        }
    }

    @Test func aSurfaceThatIsHandedAnotherTabLetsTheOldOneGo() {
        var tab = Self.open(.attached, attach: 3, picture: true, attaches: 3)

        expect(.surfaceShows(1, Self.other), on: &tab, effects: [.letGo(attach: 3), .dropPicture]) {
            $0.surfaces = [TabSurface(id: 1, tab: Self.other)]
            $0.open = OpenTab(Self.other)
        }

        // Handed the tab it shows, nothing happens.
        expect(.surfaceShows(1, Self.other), on: &tab)
    }

    @Test func aSurfaceOfAnotherTabThatComesIntoSightTakesTheOpenTabsPlace() {
        var tab = Self.open(.rejoining, attach: 2, attaches: 2)

        expect(.surfaceAppeared(2, Self.other), on: &tab, effects: [.letGo(attach: 2)]) {
            $0.surfaces.append(TabSurface(id: 2, tab: Self.other))
            $0.open = OpenTab(Self.other)
        }
    }

    // MARK: The session

    @Test func aPaintAttachesTheTabAndPutsItsViewIntoTheSurface() {
        var tab = Self.open(.rejoining, attach: 2, attaches: 2)

        tab.open?.isSlow = true

        expect(.painted(attach: 2), on: &tab, effects: [.place(attach: 2, surface: 1)]) {
            $0.open?.attachment = SessionAttachment(phase: .attached)
            $0.open?.hasPicture = true
            $0.open?.isSlow = false
        }
    }

    @Test func aPaintWhileNoSurfaceIsInSightWaitsForOne() {
        var tab = Self.open(.rejoining, attach: 2, attaches: 2)

        tab.surfaces = []

        expect(.painted(attach: 2), on: &tab, effects: [.place(attach: 2, surface: nil)]) {
            $0.open?.attachment = SessionAttachment(phase: .attached)
            $0.open?.hasPicture = true
        }
    }

    /// What an attach that was let go of still reports is dropped by its number.
    @Test(arguments: [TabAction.painted(attach: 1), .lost(attach: 1, .connectionLost, unconfirmed: .keys), .slow(attach: 1)])
    func whatAnEarlierAttachReportsIsDropped(late: TabAction) {
        var tab = Self.open(.rejoining, attach: 2, attaches: 2)

        expect(late, on: &tab)

        tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)

        expect(late, on: &tab)
    }

    @Test func anAttachedTabWhoseConnectionGoesWaitsWithItsPictureAndWhatWasTypedIsInDoubt() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.lost(attach: 1, .connectionLost, unconfirmed: .keys), on: &tab, effects: [.attachLater(Self.one)]) {
            $0.open?.attachment = SessionAttachment(phase: .reconnecting(hasView: true))
            $0.doubts[Self.one] = TabDoubt(.keys, ofAttach: 1)
        }

        // Its wait over, it lets go of the client that is gone and attaches anew,
        // under another number.
        expect(.attachDue(Self.one), on: &tab, effects: [.letGo(attach: 1), .attach(Self.attach(2)), .slowLater(attach: 2)]) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining)
            $0.open?.attach = 2
            $0.attaches = 2
        }
    }

    @Test func aWaitThatIsOverWhileTheAppIsAwayAttachesNothing() {
        var tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)
        var away = Self.ready

        away.isThere = false

        expect(.attachDue(Self.one), on: &tab, facts: away)
    }

    @Test func aWaitThatIsOverWhileTheMachineIsNotReachedWaitsOn() {
        var tab = Self.open(.reconnecting(hasView: true), attach: 1, picture: true, attaches: 1)
        var facts = Self.ready

        facts.isMachineReached = false

        expect(.attachDue(Self.one), on: &tab, facts: facts)
    }

    /// The phone's limit: a session that is there and says nothing is asked twice.
    @Test func aSessionThatDoesNotAnswerIsTriedOnceMoreAndThenLost() {
        var tab = Self.open(.rejoining, attach: 1, attaches: 1)

        expect(.lost(attach: 1, .noAnswer, unconfirmed: nil), on: &tab, effects: [.letGo(attach: 1), .attachLater(Self.one)]) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining, tries: 1)
            $0.open?.attach = nil
        }

        expect(.attachDue(Self.one), on: &tab, effects: [.attach(Self.attach(2)), .slowLater(attach: 2)]) {
            $0.open?.attach = 2
            $0.attaches = 2
        }

        expect(.lost(attach: 2, .noAnswer, unconfirmed: nil), on: &tab) {
            $0.open?.attachment = SessionAttachment(phase: .lost(.noAnswer), tries: 1)
        }
    }

    /// A session lives on while a window shows it, so a tab whose shell ended lets
    /// go, and attaches no more by itself.
    @Test func aTabWhoseShellEndedLetsGoAndSaysThatItsSessionEnded() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.shellEnded(attach: 1), on: &tab, effects: [.letGo(attach: 1)]) {
            $0.open?.attachment = SessionAttachment(phase: .lost(.sessionEnded))
            $0.open?.attach = nil
        }

        let before = tab

        #expect(tab.show(Self.ready).isEmpty)
        #expect(tab == before)

        expect(.shellEnded(attach: 1), on: &tab)
    }

    @Test func aTabAnotherZuttoTookIsNotAttachedAgainByItself() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.lost(attach: 1, .replaced, unconfirmed: nil), on: &tab) {
            $0.open?.attachment = SessionAttachment(phase: .lost(.replaced))
        }

        let before = tab

        #expect(tab.show(Self.ready).isEmpty)
        #expect(tab == before)

        expect(.tryAgain(Self.one), on: &tab)
        expect(.attachDue(Self.one), on: &tab)
    }

    @Test func aMessageInDoubtIsWhatIsToldWhenKeysAreInDoubtToo() {
        var tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)

        tab.doubts[Self.one] = TabDoubt(.message("ls"), ofAttach: 1)

        expect(.endAnswered(attach: 1, Self.one, inDoubt: .keys), on: &tab) {
            $0.doubts[Self.one]?.add(.keys, ofAttach: 1)
        }

        #expect(tab.doubts[Self.one]?.input == .message("ls"))

        expect(.endAnswered(attach: 1, Self.one, inDoubt: .message("pwd")), on: &tab) {
            $0.doubts[Self.one]?.add(.message("pwd"), ofAttach: 1)
        }

        #expect(tab.doubts[Self.one]?.input == .message("pwd"))

        expect(.doubtDealtWith(Self.one), on: &tab) {
            $0.doubts[Self.one] = nil
        }
    }

    /// A tab has two attaches in doubt at once: the one that was let go of with its
    /// screen, whose machine is asked for seconds how it ended, and the one it was
    /// opened again with, whose connection went. What the two say comes in either
    /// order. The later attach's message is never replaced by the earlier one's,
    /// and the earlier one's is not lost: both are told, in the order they were
    /// sent, whichever was heard first.
    @Test(arguments: [true, false])
    func theMessagesOfTwoAttachesOfOneTabAreBothTold(theEarlierIsHeardFirst: Bool) {
        var tab = Self.open(.attached, attach: 2, picture: true, attaches: 2)

        tab.asked = [1]

        let verdict = TabAction.endAnswered(attach: 1, Self.one, inDoubt: .message("m1"))
        let loss = TabAction.lost(attach: 2, .connectionLost, unconfirmed: .message("m2"))

        _ = tabReduce(tab: &tab, action: theEarlierIsHeardFirst ? verdict : loss) { _ in Self.ready }

        #expect(tab.doubts[Self.one]?.input == .message(theEarlierIsHeardFirst ? "m1" : "m2"))

        _ = tabReduce(tab: &tab, action: theEarlierIsHeardFirst ? loss : verdict) { _ in Self.ready }

        #expect(tab.doubts[Self.one]?.input == .message("m1\nm2"))
        #expect(tab.asked.isEmpty)

        // Dealt with, nothing of either stays.
        _ = tabReduce(tab: &tab, action: .doubtDealtWith(Self.one)) { _ in Self.ready }

        #expect(tab.doubts.isEmpty)
    }

    /// Keys of one attach and a message of the other: the message is what is told,
    /// whichever attach it is of and whichever was heard first.
    @Test(arguments: [true, false], [true, false])
    func aMessageOfOneAttachIsToldOverTheKeysOfTheOther(theEarlierHasTheMessage: Bool, theEarlierIsHeardFirst: Bool) {
        var tab = Self.open(.attached, attach: 2, picture: true, attaches: 2)

        tab.asked = [1]

        let verdict = TabAction.endAnswered(attach: 1, Self.one, inDoubt: theEarlierHasTheMessage ? .message("m") : .keys)
        let loss = TabAction.lost(attach: 2, .connectionLost, unconfirmed: theEarlierHasTheMessage ? .keys : .message("m"))

        _ = tabReduce(tab: &tab, action: theEarlierIsHeardFirst ? verdict : loss) { _ in Self.ready }
        _ = tabReduce(tab: &tab, action: theEarlierIsHeardFirst ? loss : verdict) { _ in Self.ready }

        #expect(tab.doubts[Self.one]?.input == .message("m"))
    }

    /// An earlier attach whose machine says that it ended the ordinary way takes
    /// nothing from what a later one has in doubt.
    @Test func anEarlierAttachThatEndedInOrderLeavesTheLaterOnesDoubt() {
        var tab = Self.open(.attached, attach: 2, picture: true, attaches: 2)

        tab.asked = [1]

        _ = tabReduce(tab: &tab, action: .lost(attach: 2, .connectionLost, unconfirmed: .message("m2"))) { _ in Self.ready }
        _ = tabReduce(tab: &tab, action: .endAnswered(attach: 1, Self.one, inDoubt: nil)) { _ in Self.ready }

        #expect(tab.doubts[Self.one]?.input == .message("m2"))
        #expect(tab.asked.isEmpty)
    }

    /// The machine is asked how the program of an attach ended that was let go of
    /// with something typed that is not settled, and the state knows it until the
    /// answer is in: nothing is in doubt when the machine says that the program
    /// read everything.
    @Test func theStateKnowsWhichAnswersAreAwaited() {
        var tab = Self.open(.unattached, attach: nil, picture: true, attaches: 2)

        expect(.endAsked(attach: 1), on: &tab) {
            $0.asked = [1]
        }

        expect(.endAsked(attach: 2), on: &tab) {
            $0.asked = [1, 2]
        }

        expect(.endAnswered(attach: 1, Self.one, inDoubt: nil), on: &tab) {
            $0.asked = [2]
        }

        expect(.endAnswered(attach: 2, Self.one, inDoubt: .keys), on: &tab) {
            $0.asked = []
            $0.doubts[Self.one] = TabDoubt(.keys, ofAttach: 2)
        }
    }

    /// What is in doubt is the tab's, not the surface's: it is kept of a tab that is
    /// not open, as one whose attach was closed with its screen, and it stays when
    /// the open tab is put away.
    @Test func whatIsInDoubtIsKeptByTheTabWhetherOrNotItIsOpen() {
        var tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)

        expect(.endAnswered(attach: 2, Self.other, inDoubt: .keys), on: &tab) {
            $0.doubts[Self.other] = TabDoubt(.keys, ofAttach: 2)
        }

        expect(.endAnswered(attach: 1, Self.one, inDoubt: .message("ls")), on: &tab) {
            $0.doubts[Self.one] = TabDoubt(.message("ls"), ofAttach: 1)
        }

        expect(.surfaceDisappeared(1), on: &tab, effects: [.putAwaySoon]) {
            $0.surfaces = []
        }

        expect(.putAwayDue, on: &tab, effects: [.dropPicture]) {
            $0.open = nil
        }

        let told = tab.doubts.mapValues { $0.input }

        #expect(told == [Self.one: .message("ls"), Self.other: .keys])

        expect(.doubtDealtWith(Self.other), on: &tab) {
            $0.doubts[Self.other] = nil
        }

        expect(.doubtDealtWith(Self.one), on: &tab) {
            $0.doubts = [:]
        }
    }

    /// An attach that is asked for while no surface is in sight, as in the turn
    /// after the last one went, is not made, and the tab waits to be shown: left
    /// "attaching" it would never ask again.
    @Test func anAttachThatIsSkippedPutsTheTabBackToWaitToBeShown() {
        var tab = Self.open(.rejoining, attach: nil, attaches: 1)

        tab.surfaces = []

        expect(.attachDue(Self.one), on: &tab) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
        }

        tab = Self.open(.reconnecting(hasView: true), attach: 1, picture: true, attaches: 1)
        tab.surfaces = []

        expect(.attachDue(Self.one), on: &tab, effects: [.letGo(attach: 1)]) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
            $0.open?.attach = nil
        }
    }

    @Test func anAttachThatTakesLongIsSlowUntilItIsPaintedOrGivenUp() {
        var tab = Self.open(.rejoining, attach: 1, attaches: 1)

        expect(.slow(attach: 1), on: &tab) {
            $0.open?.isSlow = true
        }

        expect(.lost(attach: 1, .unreachable, unconfirmed: nil), on: &tab, effects: [.letGo(attach: 1), .attachLater(Self.one)]) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining, tries: 1)
            $0.open?.attach = nil
            $0.open?.isSlow = false
        }

        // One that is attached by then is not slow.
        tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.slow(attach: 1), on: &tab)
    }

    // MARK: The person

    /// Try Again on an opening that takes long gives the attach up, and the tab
    /// attaches anew when it is shown, which is at once.
    @Test func tryingAnOpeningAgainGivesTheAttachUp() {
        var tab = Self.open(.rejoining, attach: 1, attaches: 1)

        tab.open?.isSlow = true

        expect(.tryAgain(Self.one), on: &tab, effects: [.letGo(attach: 1)]) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
            $0.open?.attach = nil
            $0.open?.isSlow = false
        }

        #expect(tab.show(Self.ready) == [.attach(Self.attach(2)), .slowLater(attach: 2)])
    }

    @Test func tryingALostTabAgainLetsItWaitToBeShown() {
        var tab = Self.open(.lost(.noAnswer), attach: 2, picture: true, attaches: 2)

        tab.open?.attachment = SessionAttachment(phase: .lost(.noAnswer), tries: 1)

        expect(.tryAgain(Self.one), on: &tab, effects: [.letGo(attach: 2)]) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
            $0.open?.attach = nil
        }
    }

    @Test func tryingATabWhoseMachineIsNotConnectedTriesTheMachine() {
        var tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)
        var facts = Self.ready

        facts.isConnected = false

        expect(.tryAgain(Self.one), on: &tab, facts: facts, machineToTry: Self.machine)
    }

    @Test func tryingATabThatIsNotOpenDoesNothing() {
        var tab = Self.open(.lost(.noAnswer), attach: 2, attaches: 2)

        expect(.tryAgain(Self.other), on: &tab)
        expect(.showHere(Self.other), on: &tab)
    }

    /// The one attach that takes a session from another Zutto: the person's.
    @Test func showingATakenTabHereTakesItBackWithOneAttach() {
        var tab = Self.open(.lost(.replaced), attach: 1, picture: true, attaches: 1)

        expect(.showHere(Self.one), on: &tab, effects: [.letGo(attach: 1), .attach(Self.attach(2, takingBack: true)), .slowLater(attach: 2)]) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining)
            $0.open?.attach = 2
            $0.attaches = 2
            $0.open?.takesBack = true
        }
    }

    @Test func showingATakenTabHereWhileItCannotAttachTakesNothingLater() {
        var tab = Self.open(.lost(.replaced), attach: 1, picture: true, attaches: 1)
        var facts = Self.ready

        facts.isMachineReached = false

        expect(.showHere(Self.one), on: &tab, facts: facts, effects: [.letGo(attach: 1)]) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
            $0.open?.attach = nil
        }

        // The attach it makes once it can keeps another Zutto's window.
        #expect(tab.show(Self.ready) == [.attach(Self.attach(2)), .slowLater(attach: 2)])
    }

    @Test func showingHereATabThatNobodyTookDoesNothing() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.showHere(Self.one), on: &tab)
    }

    @Test func startingAnEndedTabAgainAsksItsMachineAndWaitsForTheAnswer() {
        var tab = Self.open(.lost(.sessionEnded), attach: 1, picture: true, attaches: 1)
        var facts = Self.ready

        facts.sessionRuns = false
        facts.ending = .asked

        expect(.startAgain(Self.one), on: &tab, facts: facts, effects: [.letGo(attach: 1)], sessionToStart: Self.one) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining)
            $0.open?.attach = nil
        }

        // A tab that is not open is started all the same, and nothing of it changes here.
        expect(.startAgain(Self.other), on: &tab, facts: facts, sessionToStart: Self.other)
    }

    /// The agent's word that the session ended can overtake the end of the tab's own
    /// connection: the attach that is still there is the ended session's, and is
    /// let go of before the start is asked for, in every phase that has one.
    @Test(arguments: [SessionAttachmentPhase.attached, .rejoining, .reconnecting(hasView: true), .lost(.noAnswer)])
    func startingAgainLetsGoOfTheEndedSessionsAttachFirst(phase: SessionAttachmentPhase) {
        var tab = Self.open(phase, attach: 1, picture: true, attaches: 1)
        var facts = Self.ready

        facts.sessionRuns = false
        facts.ending = .lost

        expect(.startAgain(Self.one), on: &tab, facts: facts, effects: [.letGo(attach: 1)], sessionToStart: Self.one) {
            $0.open?.attachment = SessionAttachment(phase: .rejoining)
            $0.open?.attach = nil
        }

        // A second tap while the answer is awaited changes nothing of the tab, and
        // its machine is not asked twice (`MobileState.askToStart`).
        expect(.startAgain(Self.one), on: &tab, facts: facts, sessionToStart: Self.one)
    }

    /// "Ended" over a session that its machine says runs, as when the tab's shell
    /// ended and the machine has not said so yet, or said that it runs again before
    /// the tab's connection ended: there is nothing to start, and the tab attaches
    /// anew, as on Try Again.
    @Test func startingAgainATabWhoseSessionRunsAttachesAnew() {
        var tab = Self.open(.lost(.sessionEnded), attach: nil, picture: true, attaches: 1)

        expect(.startAgain(Self.one), on: &tab) {
            $0.open?.attachment = SessionAttachment(phase: .unattached)
        }

        // Shown, which is said after every action, it attaches.
        #expect(tab.show(Self.ready) == [.attach(Self.attach(2)), .slowLater(attach: 2)])
    }

    @Test func nothingIsStartedAgainThatDidNotEnd() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)

        expect(.startAgain(Self.one), on: &tab)

        // Nor under any other cover over a session that runs.
        for phase in [SessionAttachmentPhase.rejoining, .lost(.replaced), .lost(.noAnswer), .reconnecting(hasView: true)] {
            tab = Self.open(phase, attach: nil, picture: true, attaches: 1)
            expect(.startAgain(Self.one), on: &tab)
        }
    }

    /// A start that cannot be asked changes nothing of the tab and is handed on all
    /// the same: where a change is asked it is said that this one was not. So is the
    /// start of a tab that is not in its machine's list.
    @Test func aStartThatCannotBeAskedIsHandedOnToBeSaid() {
        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)
        var facts = Self.ready

        facts.ending = .lost
        facts.canBeAsked = false

        expect(.startAgain(Self.one), on: &tab, facts: facts, sessionToStart: Self.one)

        var gone = Self.ready

        gone.isListed = false
        gone.sessionRuns = false

        expect(.startAgain(Self.one), on: &tab, facts: gone, sessionToStart: Self.one)
        expect(.startAgain(Self.other), on: &tab, facts: gone, sessionToStart: Self.other)
    }

    // MARK: Leaving, and what went

    /// Leaving in each phase: an attached tab waits with its picture and its session
    /// is told close; one still attaching is put back to wait; any other stays.
    @Test func leavingTheAppLetsGoOfTheSessionInEveryPhase() {
        var away = Self.ready

        away.isThere = false

        var tab = Self.open(.attached, attach: 3, picture: true, attaches: 3)
        var effects = tab.leave(away)
        var wanted = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 3)

        #expect(tab == wanted)
        #expect(effects == [.letGo(attach: 3)])

        tab = Self.open(.rejoining, attach: 3, attaches: 3)
        tab.open?.isSlow = true
        effects = tab.leave(away)
        wanted = Self.open(.unattached, attach: nil, attaches: 3)

        #expect(tab == wanted)
        #expect(effects == [.letGo(attach: 3)])

        // It waited for its machine with the client that had gone.
        tab = Self.open(.reconnecting(hasView: true), attach: 3, picture: true, attaches: 3)
        effects = tab.leave(away)
        wanted = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 3)

        #expect(tab == wanted)
        #expect(effects == [.letGo(attach: 3)])

        for phase in [SessionAttachmentPhase.unattached, .lost(.replaced), .lost(.noAnswer)] {
            tab = Self.open(phase, attach: phase == .unattached ? nil : 3, attaches: 3)
            wanted = tab

            #expect(tab.leave(away).isEmpty)
            #expect(tab == wanted)
        }

        tab = TabState()

        #expect(tab.leave(away).isEmpty)
    }

    @Test func aTabThatWentFromItsMachinesListLetsGoAndStaysCovered() {
        var gone = Self.ready

        gone.isListed = false
        gone.sessionRuns = false

        var tab = Self.open(.attached, attach: 1, picture: true, attaches: 1)
        var wanted = Self.open(.unattached, attach: nil, picture: true, attaches: 1)

        #expect(tab.letGoOfWhatWent(gone) == [.letGo(attach: 1)])
        #expect(tab == wanted)
        #expect(tab.show(gone).isEmpty)

        // A machine that is no longer listed takes its tabs with it.
        var unlisted = Self.ready

        unlisted.isMachineListed = false
        tab = Self.open(.rejoining, attach: 1, attaches: 1)
        wanted = Self.open(.unattached, attach: nil, attaches: 1)

        #expect(tab.letGoOfWhatWent(unlisted) == [.letGo(attach: 1)])
        #expect(tab == wanted)

        // A list that is not known yet says nothing of a tab.
        var unknown = Self.ready

        unknown.isListKnown = false
        unknown.isListed = false
        tab = Self.open(.reconnecting(hasView: true), attach: nil, picture: true, attaches: 1)
        wanted = tab

        #expect(tab.letGoOfWhatWent(unknown).isEmpty)
        #expect(tab == wanted)
    }
}
