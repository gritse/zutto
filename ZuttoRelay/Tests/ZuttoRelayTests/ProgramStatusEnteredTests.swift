//
//  ProgramStatusEnteredTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// When each state of a record began (`entered`): the one function that takes the
/// times, from the records before and the records now, with the moment handed in.
struct ProgramStatusEnteredTests {
    private typealias Record = RelayProgramStatus

    private static func record(
        _ state: Record.State,
        id: String = "",
        app: String? = "claude",
        entered: [Record.State: Int] = [:]
    ) -> Record {
        Record(id: id, state: state, app: app, entered: entered)
    }

    /// The records after each report in turn, the first after nothing, each at its
    /// own moment: 1000, 2000 and so on.
    private static func after(_ reports: [[Record]]) -> [Record] {
        var records: [Record] = []

        for (index, report) in reports.enumerated() {
            records = report.timed(after: records, now: (index + 1) * 1000)
        }

        return records
    }

    /// One record's states in turn.
    private static func entered(after states: [Record.State]) -> [Record.State: Int] {
        after(states.map { [record($0)] }).first?.entered ?? [:]
    }

    // MARK: A change

    @Test func recordThatWasNotThereHasTheTimeOfItsStateAndNoOther() {
        #expect(Self.entered(after: [.working]) == [.working: 1000])
        #expect(Self.entered(after: [.idle]) == [.idle: 1000])
    }

    @Test(arguments: [RelayProgramStatus.State.idle, .working, .done, .blocked, .error])
    func changeSetsTheTimeOfTheNewStateAndLeavesTheOthers(to state: RelayProgramStatus.State) {
        let before: [Record.State: Int] = [.idle: 10, .working: 20, .done: 30, .blocked: 40, .error: 50]
        let other: Record.State = state == .working ? .idle : .working
        let timed = [Self.record(state)].timed(after: [Self.record(other, entered: before)], now: 6000)
        var expected = before

        expected[state] = 6000

        #expect(timed == [Self.record(state, entered: expected)])
    }

    /// `working` and `blocked` keep their times once the record is in another state:
    /// whoever reads them can still tell when the work began.
    @Test func workingAndBlockedKeepTheirTimesAfterTheStateChanged() {
        #expect(Self.entered(after: [.working, .blocked, .done]) == [.working: 1000, .blocked: 2000, .done: 3000])
        #expect(Self.entered(after: [.working, .blocked, .done, .idle]) == [.working: 1000, .blocked: 2000, .done: 3000, .idle: 4000])
    }

    @Test func stateEnteredAgainHasTheTimeItWasLastEntered() {
        #expect(Self.entered(after: [.working, .blocked, .working]) == [.working: 3000, .blocked: 2000])
    }

    @Test func doneThenIdleHasBothTimesAndSoHasErrorThenIdle() {
        #expect(Self.entered(after: [.working, .done, .idle]) == [.working: 1000, .done: 2000, .idle: 3000])
        #expect(Self.entered(after: [.working, .error, .idle]) == [.working: 1000, .error: 2000, .idle: 3000])
    }

    // MARK: No change

    @Test func sameStateAgainChangesNothing() {
        #expect(Self.entered(after: [.working, .working]) == [.working: 1000])
        #expect(Self.entered(after: [.working, .done, .done, .done]) == [.working: 1000, .done: 2000])
    }

    /// A record is the one with its `id`: a program that leaves its name out of a
    /// report, or says another, is the same program.
    @Test func anotherAppOnTheSameIDChangesNoTime() {
        let reports = [[Self.record(.working)], [Self.record(.working, app: nil)], [Self.record(.working, app: "pi")]]

        #expect(Self.after(reports) == [Self.record(.working, app: "pi", entered: [.working: 1000])])
    }

    // MARK: A moment that is not known

    @Test func stateEnteredAtAnUnknownMomentHasNoTime() {
        #expect([Self.record(.working)].timed(after: [], now: nil) == [Self.record(.working)])
    }

    /// The record was `working` before, and is again at a moment nobody knows: the
    /// earlier time of `working` would say when it was last entered, and be wrong.
    @Test func unknownMomentRemovesAnOlderTimeOfThatStateAndLeavesTheOthers() {
        let before = [Self.record(.blocked, entered: [.working: 1000, .blocked: 2000])]
        let timed = [Self.record(.working)].timed(after: before, now: nil)

        #expect(timed == [Self.record(.working, entered: [.blocked: 2000])])
    }

    @Test func sameStateAgainAtAnUnknownMomentKeepsItsTime() {
        let before = [Self.record(.working, entered: [.working: 1000])]

        #expect([Self.record(.working)].timed(after: before, now: nil) == before)
    }

    // MARK: Several records

    @Test func ofSeveralRecordsOnlyTheOneThatChangedHasANewTime() {
        let reports = [
            [Self.record(.working), Self.record(.working, id: "task/1")],
            [Self.record(.working), Self.record(.blocked, id: "task/1")],
        ]

        #expect(Self.after(reports) == [
            Self.record(.working, entered: [.working: 1000]),
            Self.record(.blocked, id: "task/1", entered: [.working: 1000, .blocked: 2000]),
        ])
    }

    /// A report moves its record to the end of the list: the times go by the `id`,
    /// and come out in the order of the list now.
    @Test func recordsAreMatchedByTheirIDWhateverTheirPlace() {
        let reports = [
            [Self.record(.working), Self.record(.working, id: "task/1")],
            [Self.record(.working, id: "task/1"), Self.record(.done)],
        ]

        #expect(Self.after(reports) == [
            Self.record(.working, id: "task/1", entered: [.working: 1000]),
            Self.record(.done, entered: [.working: 1000, .done: 2000]),
        ])
    }

    /// Nothing is kept of a record that went away: one that comes back begins anew,
    /// with none of the times it had.
    @Test func recordThatWentAwayAndCameBackHasOnlyTheNewTime() {
        let reports = [[Self.record(.working)], [Self.record(.done)], [], [Self.record(.working)]]

        #expect(Self.after(reports) == [Self.record(.working, entered: [.working: 4000])])
        #expect(Self.after(reports + [[], [Self.record(.idle)]]) == [Self.record(.idle, entered: [.idle: 6000])])
    }

    @Test func recordThatWentAwayWhileOthersStayedHasNoneOfItsOldTimes() {
        let reports = [
            [Self.record(.working), Self.record(.blocked, id: "task/1")],
            [Self.record(.working)],
            [Self.record(.working), Self.record(.done, id: "task/1")],
        ]

        #expect(Self.after(reports) == [
            Self.record(.working, entered: [.working: 1000]),
            Self.record(.done, id: "task/1", entered: [.done: 3000]),
        ])
    }

    // MARK: Times a record brings

    /// A record that says its own times was timed where it comes from, and keeps
    /// them as they are, whatever was there before and whatever the moment is.
    @Test func recordThatBringsItsOwnTimesKeepsThem() {
        let brought = Self.record(.done, entered: [.working: 7, .done: 9])
        let before = [Self.record(.working, entered: [.working: 1000, .blocked: 2000])]

        #expect([brought].timed(after: before, now: 3000) == [brought])
        #expect([brought].timed(after: [], now: nil) == [brought])
    }

    // MARK: The names in a message

    @Test func timesAreWrittenByTheNamesOfTheirStatesAndLeftOutWhenThereIsNone() {
        let all: [Record.State: Int] = [.idle: 1, .working: 2, .done: 3, .blocked: 4, .error: 5]

        #expect(Self.record(.idle, entered: all).enteredByName == ["idle": 1, "working": 2, "done": 3, "blocked": 4, "error": 5])
        #expect(Self.record(.idle).enteredByName == nil)
    }

    @Test func onlyKnownStatesAndTimesAfter1970AreTakenFromAMessage() {
        let said = ["working": 5, "paused": 6, "done": 0, "error": -1, "idle": Int.max]

        #expect(Record.entered(named: said) == [.working: 5, .idle: Int.max])
        #expect(Record.entered(named: nil).isEmpty)
        #expect(CatalogLimits.kept(entered: said) == ["working": 5, "idle": Int.max])
        #expect(CatalogLimits.kept(entered: ["paused": 6, "done": 0]) == nil)
        #expect(CatalogLimits.kept(entered: nil) == nil)
    }
}
