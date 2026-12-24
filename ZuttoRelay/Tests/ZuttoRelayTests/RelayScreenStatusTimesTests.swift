//
//  RelayScreenStatusTimesTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// When each state of what a program reports began, taken where a session's terminal
/// reads the reports: a real headless terminal is handed the bytes of one read, and
/// then asked what it learned, as the relay does for each input. A read can hold
/// several reports, of which only the last list is told: every state a record went
/// into on the way has the moment of that read all the same.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
struct RelayScreenStatusTimesTests {
    private typealias Record = RelayProgramStatus

    /// A report of the status protocol, of the program itself or of a task.
    private static func report(_ state: String, id: String = "") -> String {
        "\u{1B}]7501;state=\(state)\(id.isEmpty ? "" : ":id=\(id)"):app=test\u{07}"
    }

    private static func record(_ state: Record.State, id: String = "", entered: [Record.State: Int] = [:]) -> Record {
        Record(id: id, state: state, app: "test", entered: entered)
    }

    /// A screen with a clock the test sets.
    private func screen(at moment: Int?) -> (screen: RelayScreen, clock: FakeWallClock) {
        let screen = RelayScreen()
        let clock = FakeWallClock(moment)

        screen.host.wallClock = clock.read

        return (screen, clock)
    }

    /// One read: the terminal is handed the bytes, and then asked what it learned.
    ///
    /// - Returns: What it tells of the programs' status, or `nil` when it tells none.
    private func read(_ text: String, on screen: RelayScreen) -> [Record]? {
        _ = screen.read(Array(text.utf8)[...])

        return told(by: screen)
    }

    private func told(by screen: RelayScreen) -> [Record]? {
        let lists = screen.takeNews().compactMap { output -> [Record]? in
            guard case .programStatusChanged(let records) = output else {
                return nil
            }

            return records
        }

        // One read tells the status once, however many reports it held.
        #expect(lists.count <= 1)

        return lists.first
    }

    // MARK: Several reports in one read

    /// The program finished and went on within one read. The last list says
    /// `working`, as the list before the read did: `done` has a time all the same,
    /// and `working` the moment it was entered again, not the one from before.
    @Test func stateARecordWentIntoAndLeftWithinOneReadHasItsTime() {
        let (screen, clock) = screen(at: 1000)

        #expect(read(Self.report("working"), on: screen) == [Self.record(.working, entered: [.working: 1000])])

        clock.set(2000)

        let told = read(Self.report("done") + Self.report("working"), on: screen)

        #expect(told == [Self.record(.working, entered: [.working: 2000, .done: 2000])])
    }

    @Test func statesEnteredAgainWithinOneReadHaveTheMomentOfThatRead() {
        let (screen, clock) = screen(at: 1000)

        _ = read(Self.report("working"), on: screen)
        clock.set(2000)
        _ = read(Self.report("blocked"), on: screen)
        clock.set(3000)

        let told = read(Self.report("working") + Self.report("blocked"), on: screen)

        #expect(told == [Self.record(.blocked, entered: [.working: 3000, .blocked: 3000])])
    }

    @Test func firstReadThatHoldsSeveralStatesHasATimeForEach() {
        let (screen, _) = screen(at: 1000)
        let told = read(Self.report("blocked") + Self.report("working") + Self.report("blocked"), on: screen)

        #expect(told == [Self.record(.blocked, entered: [.blocked: 1000, .working: 1000])])
    }

    /// A record that was cleared and reported again within one read is another
    /// record: it has none of the times the one before it had.
    @Test func recordClearedWithinAReadAndReportedAgainBeginsAnew() {
        let (screen, clock) = screen(at: 1000)

        _ = read(Self.report("working"), on: screen)
        clock.set(2000)
        _ = read(Self.report("done"), on: screen)
        clock.set(3000)

        let told = read(Self.report("clear") + Self.report("working"), on: screen)

        #expect(told == [Self.record(.working, entered: [.working: 3000])])
    }

    /// Three records in one read, each with reports of its own: a task that waited
    /// and went on, the program finishing, and a task cleared and reported again.
    /// The list is in the order the terminal has it, the last reported last.
    @Test func severalRecordsInOneReadEachHaveTheirOwnTimes() {
        let (screen, clock) = screen(at: 1000)

        _ = read(Self.report("working") + Self.report("working", id: "task/1") + Self.report("working", id: "task/2"), on: screen)
        clock.set(2000)

        let reports = [
            Self.report("blocked", id: "task/1"),
            Self.report("working", id: "task/1"),
            Self.report("done"),
            Self.report("clear", id: "task/2"),
            Self.report("idle", id: "task/2"),
        ]

        #expect(read(reports.joined(), on: screen) == [
            Self.record(.working, id: "task/1", entered: [.working: 2000, .blocked: 2000]),
            Self.record(.done, entered: [.working: 1000, .done: 2000]),
            Self.record(.idle, id: "task/2", entered: [.idle: 2000]),
        ])
    }

    /// The reports of one read have one moment, asked once, and a read without a
    /// report asks for none.
    @Test func momentIsAskedOnceForAReadWithReportsAndNotAtAllForOneWithout() {
        let screen = RelayScreen()
        let asked = Collected<Int>()

        screen.host.wallClock = {
            asked.add(1)

            return asked.all.count * 1000
        }

        #expect(read("plain text", on: screen) == nil)
        #expect(asked.all.isEmpty)

        let told = read(Self.report("working") + Self.report("blocked") + Self.report("done"), on: screen)

        #expect(told == [Self.record(.done, entered: [.working: 1000, .blocked: 1000, .done: 1000])])
        #expect(asked.all.count == 1)
        #expect(read(Self.report("idle"), on: screen)?.first?.entered[.idle] == 2000)
    }

    /// A report that the end of a read cuts in two is no report until its end came:
    /// the read with its first half tells nothing, and the state began at the moment
    /// of the read that brought the rest.
    @Test func reportCutInTwoByTheEndOfAReadHasTheMomentOfTheReadThatEndsIt() {
        let (screen, clock) = screen(at: 1000)
        let report = Self.report("working")
        let cut = report.index(report.startIndex, offsetBy: 12)

        #expect(read(String(report[..<cut]), on: screen) == nil)

        clock.set(2000)

        #expect(read(String(report[cut...]), on: screen) == [Self.record(.working, entered: [.working: 2000])])
    }

    // MARK: As if each report had come in a read of its own

    /// Many reports of three tasks, clears among them, in an order that is made up
    /// but the same in every run. A clear of `a` takes `a/b` with it.
    private static func manyReports() -> [String] {
        let states = ["idle", "working", "done", "blocked", "error", "clear"]
        let ids = ["a", "a/b", "c"]
        var seed: UInt64 = 0x5EED
        var reports: [String] = []

        for _ in 0..<400 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407

            let state = states[Int((seed >> 33) % UInt64(states.count))]
            let id = ids[Int((seed >> 40) % UInt64(ids.count))]

            reports.append(report(state, id: id))
        }

        return reports
    }

    /// One read with all the reports tells what a read for each report tells last,
    /// at the same moment, after the same reports before. The program's own record,
    /// which none of them is about, keeps the time it had.
    @Test func oneReadWithManyReportsTellsWhatAReadForEachOfThemWould() {
        let reports = Self.manyReports() + [Self.report("working", id: "c")]
        let (together, togetherClock) = screen(at: 1000)
        let (apart, apartClock) = screen(at: 1000)
        let before = Self.report("working") + Self.report("blocked", id: "a") + Self.report("done", id: "c")

        _ = read(before, on: together)
        _ = read(before, on: apart)
        togetherClock.set(2000)
        apartClock.set(2000)

        let inOne = read(reports.joined(), on: together)
        var inMany: [Record]?

        for report in reports {
            inMany = read(report, on: apart) ?? inMany
        }

        #expect(inOne != nil)
        #expect(inOne == inMany)
        #expect(inOne?.first == Self.record(.working, entered: [.working: 1000]))
        #expect(inOne?.last?.entered[.working] == 2000)
    }

    // MARK: What is kept

    /// Thousands of reports in one read, of more records than a terminal keeps, each
    /// through every state: one list is told, and what is kept of the read is that
    /// list alone, with as many records as the terminal keeps and a time for each
    /// state at most.
    @Test func manyReportsInOneReadLeaveOneListOfTheRecordsATerminalKeeps() {
        let (screen, _) = screen(at: 1000)
        let states = ["working", "blocked", "done", "error", "idle"]
        var bytes = ""

        for number in 0..<600 {
            for state in states {
                bytes += Self.report(state, id: "task/\(number)")
            }
        }

        let told = read(bytes, on: screen)
        let everyState: [Record.State: Int] = [.working: 1000, .blocked: 1000, .done: 1000, .error: 1000, .idle: 1000]

        #expect(told?.count == 256)
        #expect(told?.allSatisfy { $0.entered == everyState } == true)
        #expect(told?.last?.id == "task/599")
        #expect(screen.host.timedProgramStatus == told)
        #expect(screen.host.programStatus.count == 256)
    }

    // MARK: A moment that is not known, a clear, the shell's end

    @Test func stateEnteredWithoutAClockHasNoTimeAndLosesAnEarlierOne() {
        let (screen, clock) = screen(at: 1000)

        _ = read(Self.report("working"), on: screen)
        clock.set(2000)
        _ = read(Self.report("blocked"), on: screen)
        clock.set(nil)

        #expect(read(Self.report("working"), on: screen) == [Self.record(.working, entered: [.blocked: 2000])])
    }

    /// What the window has dropped, and what the shell's end drops, goes with its
    /// times; a record that stays through the shell's end keeps them.
    @Test func droppedRecordsTakeTheirTimesWithThemAndTheOthersKeepTheirs() {
        let (screen, clock) = screen(at: 1000)

        _ = read(Self.report("done") + Self.report("working", id: "task/1"), on: screen)
        clock.set(2000)
        screen.shellExited()

        #expect(told(by: screen) == [Self.record(.done, entered: [.done: 1000])])

        screen.clearProgramStatus()

        #expect(told(by: screen) == [])
        #expect(read(Self.report("done"), on: screen) == [Self.record(.done, entered: [.done: 2000])])
    }

    // MARK: The terminal's own list

    /// The terminal's own list, which a paint is made of, has no times: they are in
    /// the list beside it, which is what is told.
    @Test func terminalsOwnListHasNoTimes() {
        let (screen, _) = screen(at: 1000)
        let told = read(Self.report("working") + Self.report("blocked", id: "task/1"), on: screen)

        #expect(told?.allSatisfy { !$0.entered.isEmpty } == true)
        #expect(screen.programStatus == [Self.record(.working), Self.record(.blocked, id: "task/1")])
        #expect(told?.map(\.withoutTimes) == screen.programStatus)
    }
}
