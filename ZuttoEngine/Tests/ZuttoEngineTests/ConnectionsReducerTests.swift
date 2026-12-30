//
//  ConnectionsReducerTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// The reducers of the connections and of the app's presence, as whole states and
/// effects: what the state holds of a machine's connection, what each report makes of
/// it, what the app being there or away means for it, which machines may be asked
/// and on whose word, and that the connections' part makes no try itself.
///
/// The machines' agents are not followed yet in these states, so each machine that
/// may be asked shows as one whose agent is connected to (`asks`). What is made of an
/// asking where an agent is followed is `AskingTests`'.
nonisolated struct ConnectionsReducerTests {
    private static let one = Bench.machineID(1)
    private static let two = Bench.machineID(2)
    private static let start = ContinuousClock.now

    /// Two machines with a connection each, numbers 1 and 2, a key, and the app in
    /// front.
    private static func listed(_ first: ConnectionPhase = .idle, _ second: ConnectionPhase = .idle) -> MobileState {
        var state = MobileState()

        state.machines.records = [.sample(1, name: "Workshop"), .sample(2, name: "Attic", host: "attic.example")]
        state.machines.phoneKey = .ready(line: "a line")
        state.connections.numbered = 2
        state.connections.records = [one: record(1, first), two: record(2, second)]
        state.presence = .there

        return state
    }

    /// The first of those machines alone.
    private static func alone(_ phase: ConnectionPhase) -> MobileState {
        var state = listed(phase)

        state.machines.records.removeLast()
        state.connections.records[two] = nil

        return state
    }

    /// A record as the reducer leaves it in a phase: a trouble only the person can
    /// mend is what it waits for.
    private static func record(_ number: Int, _ phase: ConnectionPhase) -> ConnectionRecord {
        var record = ConnectionRecord(number: number, phase: phase)

        if case .failed(let trouble) = phase {
            record.failedWith = trouble
            record.waitsFor = trouble.waitsForThePerson ? trouble : nil
        }

        return record
    }

    /// Applies an action to a state that follows no machine's agent yet, whatever
    /// was asked before: each machine that may be asked then has its agent connected
    /// to.
    private func mobileReduce(state: inout MobileState, action: MobileAction) -> [MobileEffect] {
        state.catalog = CatalogState(zutto: "this run")

        return ZuttoEngine.mobileReduce(state: &state, action: action)
    }

    /// The effect that shows that a machine may be asked, and is.
    private static func asks(_ machine: Machine.ID) -> MobileEffect {
        .catalog(.connect(machine.catalog))
    }

    /// What the network's change is followed by, whatever is asked: whoever waits by
    /// the engine's time is told.
    private static let tellsOfTheNetwork = MobileEffect.presence(.tellOfTheNetwork)

    /// What the first machine's connection is kept with, under a number.
    private static func request(_ number: Int, user: String = "me") -> ConnectionRequest {
        ConnectionRequest(machine: one, connection: number, host: "workshop.example", port: 22, user: user)
    }

    /// The effects of the connections, and those that ask a machine.
    private static func ofConnections(_ effects: [MobileEffect]) -> [MobileEffect] {
        effects.filter { effect in
            switch effect {
            case .connections, .catalog: true
            case .machines, .lists, .presence, .askSoon, .tab, .push: false
            }
        }
    }

    /// The effect that tells the first machine's connection until when it is held
    /// back: so many seconds after the start, or no more.
    private static func held(until second: Int?) -> MobileEffect {
        .connections(.holdBack(connection: 1, until: second.map { start + .seconds($0) }))
    }

    private func reported(_ report: ConnectionReport, connection: Int = 1, after time: Duration = .zero) -> MobileAction {
        reported(report, connection: connection, at: Self.start + time)
    }

    private func reported(_ report: ConnectionReport, connection: Int = 1, at moment: ContinuousClock.Instant) -> MobileAction {
        .connections(.reported(Self.one, connection: connection, report, at: moment))
    }

    // MARK: The record

    /// The number names the connection, not one try: a machine that comes gets one,
    /// keeps it through whatever its connection reports, and gets another only when
    /// it is reached elsewhere or as somebody else.
    @Test func theNumberNamesTheConnectionAndNotOneTry() {
        var state = MobileState()

        state.machines.phoneKey = .ready(line: "a line")
        state.presence = .there

        var effects = mobileReduce(state: &state, action: .machines(.add(Self.one, .sample())))

        #expect(state.connections.records == [Self.one: ConnectionRecord(number: 1)])
        #expect(Self.ofConnections(effects) == [.connections(.keep(Self.request(1))), Self.asks(Self.one)])

        // Many reports, one connection.
        for report in [ConnectionReport.trying, .failed(.noAnswer), .trying, .opened, .doubted, .proven, .rested, .trying, .opened, .ended(.machineClosed)] {
            #expect(mobileReduce(state: &state, action: reported(report)).isEmpty)
            #expect(state.connections.records[Self.one]?.number == 1)
        }

        #expect(state.connections.records[Self.one] == Self.record(1, .failed(.ended(.machineClosed))))

        // Another name is the same connection.
        effects = mobileReduce(state: &state, action: .machines(.change(Self.one, to: .sample("Cellar"))))

        #expect(state.connections.records[Self.one]?.number == 1)
        #expect(Self.ofConnections(effects).isEmpty)

        // Another user is another connection: the one before is ended, and what it still reports is dropped.
        effects = mobileReduce(state: &state, action: .machines(.change(Self.one, to: .sample("Cellar", user: "root"))))

        #expect(state.connections.records == [Self.one: ConnectionRecord(number: 2)])
        #expect(Self.ofConnections(effects) == [
            .connections(.end(connection: 1)),
            .connections(.keep(Self.request(2, user: "root"))),
            Self.asks(Self.one),
        ])

        #expect(mobileReduce(state: &state, action: reported(.opened, connection: 1)).isEmpty)
        #expect(state.connections.records == [Self.one: ConnectionRecord(number: 2)])

        // A machine that goes takes its connection with it, and its number is not given again.
        effects = mobileReduce(state: &state, action: .machines(.remove(Self.one)))

        #expect(state.connections.records.isEmpty)
        #expect(Self.ofConnections(effects) == [.connections(.end(connection: 2))])
        #expect(state.connections.numbered == 2)
    }

    struct Told: Sendable, CustomTestStringConvertible {
        let before: ConnectionPhase
        let report: ConnectionReport
        let after: ConnectionPhase

        /// Whether the machine may be asked for it.
        var isAsked = false

        var testDescription: String {
            "\(before), \(report)"
        }
    }

    /// What each report makes of the phase. The trouble is kept as `ZuttoSSH` said it.
    @Test(arguments: [
        Told(before: .idle, report: .trying, after: .trying),
        Told(before: .failed(.noAnswer), report: .trying, after: .trying),
        Told(before: .resting, report: .trying, after: .trying),
        Told(before: .trying, report: .opened, after: .open),
        Told(before: .trying, report: .failed(.noAnswer), after: .failed(.noAnswer)),
        Told(before: .trying, report: .failed(.loginRefused), after: .failed(.loginRefused)),
        Told(before: .trying, report: .failed(.cancelled), after: .idle),

        // The app's leaving cut the try, or the try made its link when the app was away.
        Told(before: .trying, report: .cut, after: .idle),
        Told(before: .trying, report: .unused, after: .idle),
        Told(before: .open, report: .doubted, after: .doubted),
        Told(before: .doubted, report: .proven, after: .open),
        Told(before: .doubted, report: .unproven, after: .unproven),
        Told(before: .open, report: .rested, after: .resting),
        Told(before: .open, report: .ended(.machineClosed), after: .failed(.ended(.machineClosed))),
        Told(before: .doubted, report: .ended(.broke("NIOSSHError")), after: .failed(.ended(.broke("NIOSSHError")))),
        Told(before: .idle, report: .noKey, after: .idle),

        // A doubt and its proof are about a link: without one they change nothing.
        Told(before: .resting, report: .doubted, after: .resting),
        Told(before: .open, report: .proven, after: .open),

        // A program that was not run, or runs again, leaves the link as it is.
        Told(before: .open, report: .notRun(.channelRefused), after: .open),
        Told(before: .doubted, report: .notRun(.programNotStarted), after: .doubted),
        Told(before: .open, report: .ran, after: .open),
        Told(before: .heldBack, report: .trying, after: .trying),

        // The moment a hold lasted until: a machine may be asked again, and is then
        // one being connected to; one that waits for the person waits on.
        Told(before: .open, report: .pauseOver, after: .open, isAsked: true),
        Told(before: .failed(.tooSlow), report: .pauseOver, after: .idle, isAsked: true),
        Told(before: .failed(.loginRefused), report: .pauseOver, after: .failed(.loginRefused)),
    ])
    func aReportIsTheConnectionsPhase(told: Told) {
        var state = Self.listed(told.before)
        let effects = mobileReduce(state: &state, action: reported(told.report))

        // Nothing follows a report but, where the machine did not take a login, the word of its hold, and
        // where it may be asked again, the asking.
        #expect(effects == (told.report == .failed(.loginRefused) ? [Self.held(until: 60)] : []) + (told.isAsked ? [Self.asks(Self.one)] : []))
        #expect(state.connections.records[Self.one]?.phase == told.after)

        // The other machine's connection is as it was.
        #expect(state.connections.records[Self.two] == ConnectionRecord(number: 2))
    }

    @Test func withAKeyThatCannotBeUsedNothingWasAskedOfTheMachine() {
        var state = Self.listed()

        state.machines.phoneKey = .unusable

        #expect(mobileReduce(state: &state, action: reported(.noKey)).isEmpty)
        #expect(state.connections.records[Self.one]?.phase == .withoutKey)
    }

    /// A machine that refused the login has the moment kept, and what it waits for:
    /// it is held back for a minute from then, which its connection is told. A login
    /// that is taken leaves nothing of it.
    @Test func aRefusedLoginKeepsItsMomentAndWhatItWaitsFor() {
        var state = Self.listed(.trying)

        let refused = mobileReduce(state: &state, action: reported(.failed(.loginRefused), after: .seconds(7)))

        #expect(refused == [Self.held(until: 67)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(
            number: 1, phase: .failed(.loginRefused), waitsFor: .loginRefused, loginNotTakenAt: Self.start + .seconds(7), failedWith: .loginRefused
        ))
        #expect(state.connections.records[Self.one]?.heldBackUntil == Self.start + .seconds(67))

        #expect(mobileReduce(state: &state, action: reported(.trying)).isEmpty)
        #expect(state.connections.records[Self.one]?.waitsFor == .loginRefused)

        // Whoever follows its agent was told that it waits for the person: it is asked now.
        let opened = mobileReduce(state: &state, action: reported(.opened))

        #expect(opened == [Self.held(until: nil), Self.asks(Self.one)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .open))
    }

    struct NotTaken: Sendable, CustomTestStringConvertible {
        /// What the connection kept before its try.
        var kept: SSHTrouble?

        /// What the try came to.
        let report: ConnectionReport

        /// Whether the machine was asked for a login by that, which it did not take.
        let isALoginNotTaken: Bool

        var testDescription: String {
            "\(report) with \(kept.map { "\($0)" } ?? "nothing") kept"
        }
    }

    /// The hold begins where a machine was really asked for a login and did not take
    /// it: at a refusal, and when a try that asked a machine again which had refused
    /// was not finished in time or was cut by the app's leaving. Not when the machine
    /// is asked, as a try may never get that far; and a machine that never refused
    /// and is only slow is asked again as what may pass.
    @Test(arguments: [
        NotTaken(report: .failed(.loginRefused), isALoginNotTaken: true),
        NotTaken(report: .failed(.tooSlow), isALoginNotTaken: false),
        NotTaken(kept: .loginRefused, report: .failed(.tooSlow), isALoginNotTaken: true),
        NotTaken(kept: .loginRefused, report: .cut, isALoginNotTaken: true),
        NotTaken(report: .cut, isALoginNotTaken: false),
        NotTaken(kept: .keyCannotSign, report: .cut, isALoginNotTaken: false),
        NotTaken(report: .failed(.offline), isALoginNotTaken: false),
        NotTaken(kept: .loginRefused, report: .failed(.offline), isALoginNotTaken: false),
        NotTaken(report: .failed(.noAnswer), isALoginNotTaken: false),
        NotTaken(report: .failed(.refused), isALoginNotTaken: false),
        NotTaken(report: .failed(.unknownName), isALoginNotTaken: false),
        NotTaken(report: .failed(.keyCannotSign), isALoginNotTaken: false),
        NotTaken(report: .failed(.unknownHostKey(.golden)), isALoginNotTaken: false),
        NotTaken(kept: .loginRefused, report: .failed(.cancelled), isALoginNotTaken: false),
    ])
    func theHoldBeginsWhereALoginWasReallyAsked(notTaken: NotTaken) {
        var state = Self.alone(notTaken.kept.map(ConnectionPhase.failed) ?? .idle)

        // The return that asks a machine again sets nothing by the asking.
        _ = mobileReduce(state: &state, action: .enteredBackground)
        _ = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(600)))

        #expect(state.connections.records[Self.one]?.loginNotTakenAt == nil)

        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(600)))

        let effects = mobileReduce(state: &state, action: reported(notTaken.report, after: .seconds(605)))

        #expect(state.connections.records[Self.one]?.loginNotTakenAt == (notTaken.isALoginNotTaken ? Self.start + .seconds(605) : nil))
        #expect(effects == (notTaken.isALoginNotTaken ? [Self.held(until: 665)] : []))

        // Held back, it may not be asked when the network changes; otherwise that asks at once what does
        // not wait for the person.
        let waits = state.connections.records[Self.one]?.waitsFor != nil
        let following = mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(607)))

        #expect(following == (notTaken.isALoginNotTaken || waits ? [] : [Self.asks(Self.one)]) + [Self.tellsOfTheNetwork])
    }

    struct Held: Sendable, CustomTestStringConvertible {
        /// When the machine did not take a login, and when its tries were cut, in seconds.
        var notTaken: Int?
        var cuts: [Int] = []

        /// Until when it is held back by that.
        let until: Int?

        var testDescription: String {
            "not taken at \(notTaken.map(String.init) ?? "no time"), cut at \(cuts)"
        }
    }

    /// The one moment: a minute after the machine last did not take a login, a minute
    /// after the third cut, and the later of the two.
    @Test(arguments: [
        Held(until: nil),
        Held(notTaken: 5, until: 65),
        Held(cuts: [1], until: nil),
        Held(cuts: [1, 2], until: nil),
        Held(cuts: [1, 2, 3], until: 63),
        Held(notTaken: 5, cuts: [1, 2, 3], until: 65),
        Held(notTaken: 2, cuts: [1, 2, 30], until: 90),
        Held(notTaken: 5, cuts: [9], until: 65),
    ])
    func aMachineIsHeldBackUntilOneMoment(held: Held) {
        var record = ConnectionRecord(number: 1)

        record.loginNotTakenAt = held.notTaken.map { Self.start + .seconds($0) }
        record.cuts = held.cuts.map { Self.start + .seconds($0) }

        #expect(record.heldBackUntil == held.until.map { Self.start + .seconds($0) })

        // Without a moment to ask at, nothing is held back; and the moment itself is not within the hold.
        #expect(!record.isHeldBack(at: nil))

        if let until = held.until {
            #expect(record.isHeldBack(at: Self.start + .seconds(until) - .milliseconds(1)))
            #expect(!record.isHeldBack(at: Self.start + .seconds(until)))
        } else {
            #expect(!record.isHeldBack(at: Self.start))
        }
    }

    /// What does not wait for the person is not what the connection waits for.
    @Test func aTroubleThatMayPassIsNotWhatTheConnectionWaitsFor() {
        var state = Self.listed(.failed(.loginRefused))

        _ = mobileReduce(state: &state, action: reported(.trying))
        _ = mobileReduce(state: &state, action: reported(.failed(.noAnswer)))

        #expect(state.connections.records[Self.one] == Self.record(1, .failed(.noAnswer)))
    }

    /// A program the machine did not run has a place of its own in the record, as
    /// `ZuttoSSH` said it, until a program runs or a link opens.
    @Test func aProgramThatWasNotRunHasItsPlaceUntilOneRunsOrALinkOpens() {
        var state = Self.listed(.open)

        _ = mobileReduce(state: &state, action: reported(.notRun(.channelRefused)))

        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .open, notRun: .channelRefused))

        _ = mobileReduce(state: &state, action: reported(.ran))

        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .open))

        // It stays when the link goes, and goes when another opens.
        _ = mobileReduce(state: &state, action: reported(.notRun(.commandRefused)))
        _ = mobileReduce(state: &state, action: reported(.ended(.machineClosed)))

        #expect(state.connections.records[Self.one]?.notRun == .commandRefused)

        _ = mobileReduce(state: &state, action: reported(.trying))
        _ = mobileReduce(state: &state, action: reported(.opened))

        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .open))
    }

    // MARK: No retry of its own

    /// A trouble, however it reads, is followed by nothing that asks the machine: at
    /// most its connection is told until when it is held back. When to try again is
    /// decided by whoever follows the machine's agent. And when a hold's moment has
    /// come, a machine may only be asked again, which one that waits for the person
    /// may not.
    @Test(arguments: [
        ConnectionReport.failed(.noAnswer), .failed(.offline), .failed(.refused), .failed(.loginRefused), .failed(.tooSlow),
        .failed(.keyCannotSign), .failed(.unknownHostKey(.golden)), .unproven, .rested, .ended(.machineClosed), .notRun(.channelRefused),
    ])
    func nothingIsTriedAgainByItself(report: ConnectionReport) {
        var state = Self.listed(.open, .open)

        let effects = mobileReduce(state: &state, action: reported(report))

        #expect(effects == (report == .failed(.loginRefused) ? [Self.held(until: 60)] : []))

        let waits = state.connections.records[Self.one]?.waitsFor != nil

        for second in [60, 3600] {
            #expect(mobileReduce(state: &state, action: reported(.pauseOver, after: .seconds(second))) == (waits ? [] : [Self.asks(Self.one)]), "\(second) s")
        }
    }

    // MARK: The person

    struct Asked: Sendable, CustomTestStringConvertible {
        let phase: ConnectionPhase

        /// The effects of the connections' own.
        let effects: [ConnectionsEffect]

        /// Whether the machine may be asked.
        var isAsked = true

        var testDescription: String {
            "\(phase)"
        }
    }

    /// The person's try: a trouble that was kept is let go of and the machine may be
    /// asked, also while it is held back, as the hold is lifted until the try begins;
    /// a link that is there has to answer; a try under way is the try, which whoever
    /// asks waits for.
    @Test(arguments: [
        Asked(phase: .idle, effects: [.goAhead(connection: 1)]),
        Asked(phase: .failed(.loginRefused), effects: [.goAhead(connection: 1)]),
        Asked(phase: .failed(.unknownHostKey(.golden)), effects: [.goAhead(connection: 1)]),
        Asked(phase: .failed(.noAnswer), effects: [.goAhead(connection: 1)]),
        Asked(phase: .failed(.tooSlow), effects: [.goAhead(connection: 1)]),
        Asked(phase: .heldBack, effects: [.goAhead(connection: 1)]),
        Asked(phase: .unproven, effects: [.goAhead(connection: 1)]),
        Asked(phase: .resting, effects: [.goAhead(connection: 1)]),
        Asked(phase: .withoutKey, effects: [.goAhead(connection: 1)]),
        Asked(phase: .open, effects: [.prove(connection: 1)]),
        Asked(phase: .doubted, effects: [.prove(connection: 1)]),
        Asked(phase: .trying, effects: []),
    ])
    func thePersonsTryLetsGoOfWhatWasKept(asked: Asked) {
        var state = Self.listed(asked.phase)

        // The machine did not take a login a moment ago, and its tries were cut.
        state.connections.records[Self.one]?.loginNotTakenAt = Self.start
        state.connections.records[Self.one]?.cuts = [Self.start, Self.start + .seconds(1), Self.start + .seconds(2)]

        let effects = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))
        let isLetGo = asked.effects.contains(.goAhead(connection: 1))

        // The hold is lifted for their try, which the connection is told first.
        #expect(Self.ofConnections(effects) == (isLetGo ? [Self.held(until: nil)] : []) + asked.effects.map(MobileEffect.connections) + [Self.asks(Self.one)])

        guard isLetGo else {
            return
        }

        // What was kept is let go of, and the machine is one being connected to. That it did not take a
        // login a moment ago stays: once the try has begun, the hold holds again, the shorter one, as the
        // cuts count anew.
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, loginNotTakenAt: Self.start, letsATryThrough: true))
        #expect(mobileReduce(state: &state, action: reported(.trying, after: .seconds(3))) == [Self.held(until: 60)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .trying, loginNotTakenAt: Self.start))
    }

    @Test func whileTheAppIsAwayThePersonsTryAsksNothing() {
        var state = Self.listed(.failed(.loginRefused))

        state.presence = .away

        #expect(Self.ofConnections(mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))).isEmpty)
        #expect(state.connections.records[Self.one] == Self.record(1, .failed(.loginRefused)))
    }

    // MARK: There and away

    /// The first time in front: the owner is told that the app is there, and then
    /// every machine's connection is asked for.
    @Test func theFirstTimeInFrontEveryConnectionIsAskedFor() {
        var state = Self.listed()

        state.presence = .notYet

        let effects = mobileReduce(state: &state, action: .becameActive(at: Self.start))

        #expect(state.presence == .there)
        #expect(Self.ofConnections(effects) == [.connections(.there), Self.asks(Self.one), Self.asks(Self.two)])
    }

    /// Active after inactive alone, a return twice, a return without leaving: only a
    /// change from away to there is a return.
    @Test func onlyAChangeFromAwayToThereIsAReturn() {
        var state = Self.listed(.open, .failed(.loginRefused))
        let before = state

        // Active again while there: nothing for the connections, however much later.
        for _ in 0..<2 {
            let effects = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(600)))

            #expect(Self.ofConnections(effects).isEmpty)
            #expect(state.connections == before.connections)
        }

        // Away, and back: once.
        _ = mobileReduce(state: &state, action: .enteredBackground)

        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(700)))
        let again = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(701)))

        #expect(Self.ofConnections(returning) == [.connections(.there), .connections(.askAgain(connection: 2)), Self.asks(Self.one), Self.asks(Self.two)])
        #expect(Self.ofConnections(again).isEmpty)
    }

    /// Leaving, in its order: the system's time, the owner told that the app is away,
    /// the links closed. And the state says what is: nothing is asked of a machine,
    /// and what waits for the person waits on.
    @Test func leavingAsksForTimeTellsTheOwnerAndClosesTheLinks() {
        var state = Self.listed(.open, .failed(.unknownHostKey(.golden)))
        let effects = mobileReduce(state: &state, action: .enteredBackground)

        #expect(effects == [.presence(.holdBackgroundTime), .connections(.away), .connections(.closeLinks)])
        #expect(state.presence == .away)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1))
        #expect(state.connections.records[Self.two] == Self.record(2, .failed(.unknownHostKey(.golden))))

        // Told again, it left once.
        #expect(mobileReduce(state: &state, action: .enteredBackground).isEmpty)

        // The links are closed: the time goes back.
        #expect(mobileReduce(state: &state, action: .connections(.linksClosed)) == [.presence(.giveBackBackgroundTime)])
    }

    /// Away, the links are let go of, and the state says so.
    @Test(arguments: [ConnectionPhase.open, .doubted, .resting, .idle])
    func awayNoLinkIsThereAndTheStateSaysSo(phase: ConnectionPhase) {
        var state = Self.listed(phase)

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(state.connections.records[Self.one]?.phase == .idle)
        #expect(Standing(connection: state.connections.records[Self.one], catalog: nil) == .connecting(.reaching))
    }

    /// What failed stays what it was through the leaving, and a try that is under way
    /// goes on for the time the leaving has: it says itself what it came to.
    @Test(arguments: [ConnectionPhase.trying, .unproven, .failed(.noAnswer), .failed(.ended(.machineClosed)), .failed(.loginRefused), .withoutKey, .heldBack])
    func awayWhatFailedStaysAndATryGoesOn(phase: ConnectionPhase) {
        var state = Self.listed(phase)
        let before = state.connections

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(state.connections == before)
    }

    struct Cuts: Sendable, CustomTestStringConvertible {
        /// When the app's leaving cut a try of the connection, in seconds.
        let at: [Int]

        /// Whether the last of them has the machine held back.
        let isHeldBack: Bool

        /// The cuts that count after the last one, in seconds.
        let counted: [Int]

        var testDescription: String {
            "cut at \(at)"
        }
    }

    /// The counts. A try the app's leaving cut is no trouble by itself: the machine
    /// is as one that was not asked yet. This phone's key may have been offered in
    /// it, though, so the third cut within a minute has the machine held back, its
    /// try owed; cuts that lie further apart never do.
    @Test(arguments: [
        Cuts(at: [0], isHeldBack: false, counted: [0]),
        Cuts(at: [0, 20], isHeldBack: false, counted: [0, 20]),
        Cuts(at: [0, 20, 40], isHeldBack: true, counted: [0, 20, 40]),
        Cuts(at: [0, 2, 4], isHeldBack: true, counted: [0, 2, 4]),
        Cuts(at: [0, 30, 59], isHeldBack: true, counted: [0, 30, 59]),
        Cuts(at: [0, 30, 60], isHeldBack: false, counted: [30, 60]),
        Cuts(at: [0, 30, 60, 89], isHeldBack: true, counted: [30, 60, 89]),
        Cuts(at: [0, 31, 62, 93, 124], isHeldBack: false, counted: [93, 124]),
        Cuts(at: [0, 60, 120, 180], isHeldBack: false, counted: [180]),
    ])
    func theThirdCutWithinAMinuteHoldsAMachineBack(cuts: Cuts) {
        var state = Self.alone(.idle)
        var effects: [MobileEffect] = []

        for second in cuts.at {
            _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(second)))
            effects = mobileReduce(state: &state, action: reported(.cut, after: .seconds(second)))

            // Until it is held back, the machine is as one that was not asked yet.
            if second != cuts.at.last {
                #expect(state.connections.records[Self.one]?.phase == .idle, "\(second) s")
                #expect(effects.isEmpty, "\(second) s")
            }
        }

        let last = cuts.at.last ?? 0
        let expected = ConnectionRecord(
            number: 1, phase: cuts.isHeldBack ? .heldBack : .idle, cuts: cuts.counted.map { Self.start + .seconds($0) }
        )

        #expect(state.connections.records[Self.one] == expected)
        #expect(effects == (cuts.isHeldBack ? [Self.held(until: last + 60)] : []))

        // To the person a machine that is held back is one that did not answer, which they can have tried
        // again, and which is tried again by itself when its hold ends.
        #expect(Standing(connection: state.connections.records[Self.one], catalog: nil) == (cuts.isHeldBack ? .troubled(Trouble(.noAnswer, isTriedAgain: true)) : .connecting(.reaching)))

        // A return right after it asks the machine again at once, unless it is held back.
        _ = mobileReduce(state: &state, action: .enteredBackground)

        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(last + 1)))

        #expect(Self.ofConnections(returning) == [.connections(.there)] + (cuts.isHeldBack ? [] : [Self.asks(Self.one)]))

        // One that is held back may be asked once a minute is over since the last cut, by a return and by
        // a change of the network alike, as any machine that was not asked yet.
        guard cuts.isHeldBack else {
            return
        }

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(Self.ofConnections(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(last + 59)))) == [.connections(.there)])
        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(last + 59))) == [Self.tellsOfTheNetwork])
        #expect(state.connections.records[Self.one] == expected)
        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(last + 60))) == [Self.asks(Self.one), Self.tellsOfTheNetwork])

        // Asked, it is one being connected to.
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, cuts: cuts.counted.map { Self.start + .seconds($0) }))

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(Self.ofConnections(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(last + 60)))) == [.connections(.there), Self.asks(Self.one)])

        // That try is cut too: it is a first cut again, and the return asks at once. Two more hold back anew.
        for (count, second) in [61, 63, 65].enumerated() {
            let moment = Self.start + .seconds(last + second)

            _ = mobileReduce(state: &state, action: reported(.trying, at: moment - .seconds(1)))
            _ = mobileReduce(state: &state, action: .enteredBackground)

            let effects = mobileReduce(state: &state, action: reported(.cut, at: moment))
            let returning = mobileReduce(state: &state, action: .becameActive(at: moment))

            // The connection is told what the hold is now: none after the first, and a new one with the third.
            #expect(effects == [[Self.held(until: nil)], [], [Self.held(until: last + 65 + 60)]][count], "\(second) s")
            #expect(Self.ofConnections(returning) == [.connections(.there)] + (count < 2 ? [Self.asks(Self.one)] : []), "\(second) s")
        }
    }

    struct Owed: Sendable, CustomTestStringConvertible {
        let phase: ConnectionPhase
        var isAway = false
        var key = PhoneKeyState.ready(line: "a line")

        /// Whether the machine may be asked when its pause is over.
        let isAsked: Bool

        var testDescription: String {
            "\(phase)\(isAway ? ", away" : "")"
        }
    }

    /// When the moment a machine was held back until is over and the app is in front,
    /// the machine may be asked again, by itself: no return and no change of the
    /// network would come. Whoever follows its agent decides what that means, and
    /// tries one whose try is owed. What waits for the person waits on, and nothing
    /// is asked while the app is away or this phone has no key.
    @Test(arguments: [
        Owed(phase: .heldBack, isAsked: true),
        Owed(phase: .heldBack, isAway: true, isAsked: false),
        Owed(phase: .heldBack, key: .unusable, isAsked: false),
        Owed(phase: .failed(.tooSlow), isAsked: true),
        Owed(phase: .failed(.noAnswer), isAsked: true),
        Owed(phase: .failed(.loginRefused), isAsked: false),
        Owed(phase: .failed(.keyCannotSign), isAsked: false),
        Owed(phase: .idle, isAsked: true),
        Owed(phase: .trying, isAsked: true),
        Owed(phase: .open, isAsked: true),
        Owed(phase: .resting, isAsked: true),
    ])
    func whenThePauseIsOverInFrontAMachineMayBeAskedAgain(owed: Owed) {
        var state = Self.alone(owed.phase)

        state.machines.phoneKey = owed.key
        state.connections.records[Self.one]?.loginNotTakenAt = Self.start
        state.connections.records[Self.one]?.cuts = [Self.start, Self.start + .seconds(1), Self.start + .seconds(2)]

        if owed.isAway {
            state.presence = .away
        }

        // A word that comes too early asks nothing: the moment is the state's. Only what a try that is
        // under way or a link that is there carries is not held back.
        let isCarried = owed.phase == .trying || owed.phase.hasLink

        #expect(mobileReduce(state: &state, action: reported(.pauseOver, after: .seconds(61))) == (isCarried ? [Self.asks(Self.one)] : []))

        let effects = mobileReduce(state: &state, action: reported(.pauseOver, after: .seconds(62)))

        #expect(effects == (owed.isAsked ? [Self.asks(Self.one)] : []))

        // And a word of a connection that is no more asks nothing.
        #expect(mobileReduce(state: &state, action: reported(.pauseOver, connection: 7, after: .seconds(62))).isEmpty)
    }

    /// A kept key that did not sign is asked again at each return, as the phone may
    /// have been unlocked: but each of those tries may offer the key, so the cuts
    /// count for it too, and the third holds it back until the minute is over.
    @Test func aKeyThatDidNotSignIsHeldBackByItsCutsToo() {
        var state = Self.alone(.failed(.keyCannotSign))

        for second in [0, 3, 6] {
            _ = mobileReduce(state: &state, action: .enteredBackground)

            let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(second)))

            #expect(returning.contains(.connections(.askAgain(connection: 1))), "\(second) s")

            _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(second)))
            _ = mobileReduce(state: &state, action: .enteredBackground)
            _ = mobileReduce(state: &state, action: reported(.cut, after: .seconds(second + 2)))

            #expect(state.connections.records[Self.one]?.phase == .failed(.keyCannotSign))
            #expect(state.connections.records[Self.one]?.waitsFor == .keyCannotSign)
        }

        #expect(state.connections.records[Self.one]?.heldBackUntil == Self.start + .seconds(68))

        for second in [9, 30, 67] {
            #expect(Self.ofConnections(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(second)))) == [.connections(.there)], "\(second) s")

            _ = mobileReduce(state: &state, action: .enteredBackground)
        }

        // When the pause ends in front it waits on, for a return: only that says that the phone was unlocked.
        _ = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(67)))

        #expect(mobileReduce(state: &state, action: reported(.pauseOver, after: .seconds(68))).isEmpty)

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(68))).contains(.connections(.askAgain(connection: 1))))
    }

    /// What sets the count back: a link that opens, a login taken after the app was
    /// left, the person's own try, and another connection, as a changed record and
    /// another key of this phone's bring.
    @Test(arguments: ["a link opens", "a login is taken after the app was left", "the person tries", "the machine is reached elsewhere", "another key of this phone's"])
    func theCutsCountAnew(after what: String) {
        var state = Self.alone(.idle)

        for second in [0, 1] {
            _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(second)))
            _ = mobileReduce(state: &state, action: reported(.cut, after: .seconds(second)))
        }

        #expect(state.connections.records[Self.one]?.cuts.count == 2)

        var number = 1

        switch what {
        case "a link opens":
            _ = mobileReduce(state: &state, action: reported(.trying))
            _ = mobileReduce(state: &state, action: reported(.opened))
            _ = mobileReduce(state: &state, action: reported(.ended(.machineClosed)))

        case "a login is taken after the app was left":
            _ = mobileReduce(state: &state, action: reported(.trying))
            _ = mobileReduce(state: &state, action: reported(.unused))

        case "the person tries":
            _ = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))

        case "the machine is reached elsewhere":
            _ = mobileReduce(state: &state, action: .machines(.change(Self.one, to: .sample(host: "cellar.example"))))
            number = 3

        default:
            _ = mobileReduce(state: &state, action: .machines(.makeNewKey))
            number = 3
        }

        #expect(state.connections.records[Self.one]?.number == number)
        #expect(state.connections.records[Self.one]?.cuts == [])

        // The next cut is a first one again.
        _ = mobileReduce(state: &state, action: .connections(.reported(Self.one, connection: number, .trying, at: Self.start + .seconds(2))))

        let effects = mobileReduce(state: &state, action: .connections(.reported(Self.one, connection: number, .cut, at: Self.start + .seconds(2))))

        #expect(effects.isEmpty)
        #expect(state.connections.records[Self.one]?.phase == .idle)
    }

    /// A machine that refused this phone's key within the minute is held back by the
    /// first cut: the person's own try was left before the machine answered, and the
    /// return does not ask once more. Its try is owed until the minute is over.
    @Test func aCutWithinTheMinuteOfARefusalHoldsBackAtOnce() {
        var state = Self.alone(.trying)

        _ = mobileReduce(state: &state, action: reported(.failed(.loginRefused)))
        _ = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))
        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(5)))
        _ = mobileReduce(state: &state, action: .enteredBackground)

        // The hold is the one the refusal began: the connection knows it already.
        #expect(mobileReduce(state: &state, action: reported(.cut, after: .seconds(7))).isEmpty)
        #expect(state.connections.records[Self.one] == ConnectionRecord(
            number: 1, phase: .heldBack, loginNotTakenAt: Self.start, cuts: [Self.start + .seconds(7)]
        ))

        #expect(Self.ofConnections(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(10)))) == [.connections(.there)])

        // The person stays: when the minute after the refusal is over, the machine is asked.
        #expect(mobileReduce(state: &state, action: reported(.pauseOver, after: .seconds(60))) == [Self.asks(Self.one)])

        // And so a return then does, had the person left.
        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(60))).contains(Self.asks(Self.one)))
    }

    /// A try that a return began for a machine that refused the login, and that the
    /// next leaving cut, leaves the machine waiting for the person as before: and it
    /// was asked for a login then, so the minute begins anew.
    @Test func aCutLeavesWhatTheConnectionKeptBefore() {
        var state = Self.alone(.failed(.loginRefused))

        state.connections.records[Self.one]?.loginNotTakenAt = Self.start
        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(60)))

        #expect(mobileReduce(state: &state, action: reported(.cut, after: .seconds(62))) == [Self.held(until: 122)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(
            number: 1, phase: .failed(.loginRefused), waitsFor: .loginRefused, loginNotTakenAt: Self.start + .seconds(62), cuts: [Self.start + .seconds(62)],
            failedWith: .loginRefused
        ))
    }

    /// A login the machine took after the app was left leaves nothing kept: the link
    /// was closed again, and the return asks anew, also where whoever follows the
    /// machine's agent was told that it waits for the person.
    @Test func aLoginTakenAfterTheAppWasLeftLeavesNothingKept() {
        var state = Self.listed(.failed(.loginRefused))

        state.connections.records[Self.one]?.loginNotTakenAt = Self.start
        _ = mobileReduce(state: &state, action: reported(.trying))
        _ = mobileReduce(state: &state, action: .enteredBackground)
        _ = mobileReduce(state: &state, action: reported(.unused))

        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, owesATry: true))
        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(1))).contains(Self.asks(Self.one)))
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1))
    }

    /// An app that goes to the background before it ever was in front left nothing.
    @Test func anAppThatWasNeverInFrontLeavesNothing() {
        var state = Self.listed()

        state.presence = .notYet

        #expect(mobileReduce(state: &state, action: .enteredBackground).isEmpty)
        #expect(state.presence == .notYet)
    }

    @Test func whenTheSystemsTimeEndsTheLinksAreClosedAtOnce() {
        var state = Self.listed(.open)

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .backgroundTimeEnds) == [.connections(.closeLinksNow), .presence(.giveBackBackgroundTime)])
    }

    /// A return while the links of the leaving still close asks for the connections
    /// at once, and the time goes back when the owner says that the links are closed,
    /// wherever the app is then.
    @Test func theTimeGoesBackWhenTheLinksAreClosedAlsoAfterAReturn() {
        var state = Self.listed(.open)

        _ = mobileReduce(state: &state, action: .enteredBackground)

        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start))

        #expect(state.presence == .there)
        #expect(Self.ofConnections(returning) == [.connections(.there), Self.asks(Self.one), Self.asks(Self.two)])
        #expect(!returning.contains(.presence(.giveBackBackgroundTime)))
        #expect(mobileReduce(state: &state, action: .connections(.linksClosed)) == [.presence(.giveBackBackgroundTime)])
    }

    // MARK: What a return asks again

    struct Returned: Sendable, CustomTestStringConvertible {
        let phase: ConnectionPhase
        let away: Duration

        /// The effects of the connections' own, and whether the machine may be asked.
        let effects: [ConnectionsEffect]
        let isAsked: Bool

        var testDescription: String {
            "\(phase) after \(away)"
        }
    }

    /// The table of what only the person can mend, at a return: a refused login is
    /// asked again once a minute at most, a key that did not sign each time unless
    /// the machine is held back, as another machine's host key, and one that nobody trusted
    /// yet and a server this app cannot speak with never. Everything else may be asked. What is asked again has the one try the
    /// engine begins itself, as the trouble stays kept through it, and whoever
    /// follows the machine's agent asks beside it and waits for that try.
    @Test(arguments: [
        Returned(phase: .failed(.loginRefused), away: .seconds(59), effects: [], isAsked: false),
        Returned(phase: .failed(.loginRefused), away: .seconds(60), effects: [.askAgain(connection: 1)], isAsked: true),
        Returned(phase: .failed(.loginRefused), away: .seconds(3600), effects: [.askAgain(connection: 1)], isAsked: true),
        Returned(phase: .failed(.keyCannotSign), away: .seconds(1), effects: [.askAgain(connection: 1)], isAsked: true),
        Returned(phase: .failed(.unknownHostKey(.golden)), away: .seconds(3600), effects: [], isAsked: false),
        Returned(phase: .failed(.otherHostKey(shown: .golden, kept: .golden)), away: .seconds(1), effects: [.askAgain(connection: 1)], isAsked: true),
        Returned(phase: .failed(.notSSH), away: .seconds(3600), effects: [], isAsked: false),
        Returned(phase: .failed(.nothingInCommon), away: .seconds(3600), effects: [], isAsked: false),
        Returned(phase: .failed(.noAnswer), away: .seconds(1), effects: [], isAsked: true),
        Returned(phase: .failed(.offline), away: .seconds(1), effects: [], isAsked: true),
        Returned(phase: .open, away: .seconds(1), effects: [], isAsked: true),
        Returned(phase: .resting, away: .seconds(1), effects: [], isAsked: true),
        Returned(phase: .unproven, away: .seconds(1), effects: [], isAsked: true),
    ])
    func aReturnAsksAgainWhatLeavingMayHaveMended(returned: Returned) {
        var state = Self.alone(returned.phase)

        // The machine refused the login at the start.
        if returned.phase == .failed(.loginRefused) {
            state.connections.records[Self.one]?.loginNotTakenAt = Self.start
        }

        _ = mobileReduce(state: &state, action: .enteredBackground)

        let effects = mobileReduce(state: &state, action: .becameActive(at: Self.start + returned.away))

        #expect(Self.ofConnections(effects) == ([.there] + returned.effects).map(MobileEffect.connections) + (returned.isAsked ? [Self.asks(Self.one)] : []))

        // What waits for the person stands as it stood until the machine answers.
        if returned.phase.waitsForThePerson {
            #expect(state.connections.records[Self.one]?.phase == returned.phase)
            #expect(state.connections.records[Self.one]?.waitsFor != nil)
        }
    }

    /// How a try and a return meet: a try that is under way when the app comes back,
    /// as the leaving left it running, is the return's try. The engine begins none
    /// beside it, whatever the connection kept before, and whoever asks waits for it.
    @Test func aReturnBeginsNoTryBesideOneThatIsUnderWay() {
        var state = Self.listed(.trying, .failed(.loginRefused))

        _ = mobileReduce(state: &state, action: reported(.trying))
        _ = mobileReduce(state: &state, action: .connections(.reported(Self.two, connection: 2, .trying, at: Self.start)))
        _ = mobileReduce(state: &state, action: .enteredBackground)

        let before = state.connections
        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(3600)))

        #expect(Self.ofConnections(returning) == [.connections(.there), Self.asks(Self.one), Self.asks(Self.two)])
        #expect(state.connections == before)
    }

    /// A machine asked again by a return keeps what it waits for until it answers.
    /// When the next leaving cuts that try, the machine waits for the person as
    /// before, and is not asked again within the minute after the cut.
    @Test func aTryAReturnBeganAndTheNextLeavingCutIsNoSecondLoginWithinTheMinute() {
        var state = Self.alone(.failed(.loginRefused))

        state.connections.records[Self.one]?.loginNotTakenAt = Self.start

        _ = mobileReduce(state: &state, action: .enteredBackground)

        let first = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(60)))

        #expect(first.contains(.connections(.askAgain(connection: 1))))

        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(60)))
        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(state.connections.records[Self.one]?.phase == .trying)

        _ = mobileReduce(state: &state, action: reported(.cut, after: .seconds(62)))

        #expect(state.connections.records[Self.one]?.phase == .failed(.loginRefused))

        // The minute counts from the cut: until then the machine may have been asked.
        for later in [63, 100, 121] {
            let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(later)))

            #expect(Self.ofConnections(returning) == [.connections(.there)], "\(later) s")

            _ = mobileReduce(state: &state, action: .enteredBackground)
        }

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(122))).contains(.connections(.askAgain(connection: 1))))
    }

    /// A machine that did not take a login is asked by nothing but the person within
    /// the minute, whatever its connection says now: the return's try ended as too
    /// slow, and neither a change of the network nor the next return asks once more.
    @Test func withinTheMinuteNothingAsksAMachineThatDidNotTakeALoginWhateverThePhase() {
        var state = Self.alone(.failed(.loginRefused))

        state.connections.records[Self.one]?.loginNotTakenAt = Self.start

        _ = mobileReduce(state: &state, action: .enteredBackground)
        _ = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(60)))
        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(60)))

        #expect(mobileReduce(state: &state, action: reported(.failed(.tooSlow), after: .seconds(70))) == [Self.held(until: 130)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .failed(.tooSlow), loginNotTakenAt: Self.start + .seconds(70), failedWith: .tooSlow))

        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(71))) == [Self.tellsOfTheNetwork])

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(Self.ofConnections(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(129)))) == [.connections(.there)])
        #expect(state.connections.records[Self.one]?.phase == .failed(.tooSlow))

        // And the person's try is a try at any time: the hold is lifted until it has begun.
        #expect(Self.ofConnections(mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))) == [
            Self.held(until: nil), .connections(.goAhead(connection: 1)), Self.asks(Self.one),
        ])

        #expect(mobileReduce(state: &state, action: reported(.trying, after: .seconds(129))) == [Self.held(until: 130)])
        #expect(mobileReduce(state: &state, action: reported(.failed(.noAnswer), after: .seconds(129))).isEmpty)
        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(129))) == [Self.tellsOfTheNetwork])

        // The minute is over: it may be asked as any machine that was not reached.
        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(130))) == [Self.asks(Self.one), Self.tellsOfTheNetwork])
    }

    /// A machine that refused long ago and whose try at a return never reached it, as
    /// there was no network, is held back by nothing: the network that comes a
    /// moment later has it asked.
    @Test func aReturnsTryWithoutANetworkHoldsNothingBack() {
        var state = Self.alone(.failed(.loginRefused))

        state.connections.records[Self.one]?.loginNotTakenAt = Self.start

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(600))).contains(.connections(.askAgain(connection: 1))))

        _ = mobileReduce(state: &state, action: reported(.trying, after: .seconds(600)))

        #expect(mobileReduce(state: &state, action: reported(.failed(.offline), after: .seconds(600))).isEmpty)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .failed(.offline), loginNotTakenAt: Self.start, failedWith: .offline))
        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start + .seconds(602))) == [Self.asks(Self.one), Self.tellsOfTheNetwork])
    }

    // MARK: The network

    /// A change of the network in front: a link that is there has to answer, every
    /// machine may be asked but one that waits for the person, a try under way goes
    /// on, and whoever waits by the engine's time is told.
    @Test(arguments: [
        Asked(phase: .open, effects: [.prove(connection: 1)]),
        Asked(phase: .doubted, effects: [.prove(connection: 1)]),
        Asked(phase: .resting, effects: []),
        Asked(phase: .unproven, effects: []),
        Asked(phase: .failed(.offline), effects: []),
        Asked(phase: .failed(.ended(.machineClosed)), effects: []),
        Asked(phase: .trying, effects: []),
        Asked(phase: .failed(.loginRefused), effects: [], isAsked: false),
        Asked(phase: .failed(.keyCannotSign), effects: [], isAsked: false),
        Asked(phase: .failed(.unknownHostKey(.golden)), effects: [], isAsked: false),
    ])
    func aChangeOfTheNetworkInFrontProvesWhatIsThereAndAsksForWhatIsNot(asked: Asked) {
        var state = Self.listed(asked.phase, .failed(.notSSH))
        let before = state.connections

        let effects = mobileReduce(state: &state, action: .networkChanged(at: Self.start))

        #expect(effects == asked.effects.map(MobileEffect.connections) + (asked.isAsked ? [Self.asks(Self.one)] : []) + [Self.tellsOfTheNetwork])

        // What waits for the person, a try and a link are as they were; what failed is one being connected to.
        if !asked.isAsked || asked.phase == .trying || asked.phase.hasLink {
            #expect(state.connections == before)
        } else {
            #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1))
        }
    }

    @Test func aChangeOfTheNetworkWhileTheAppIsAwayAsksNothing() {
        var state = Self.listed(.failed(.offline))

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start)).isEmpty)

        state.presence = .notYet

        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start)).isEmpty)
    }

    // MARK: This phone's key

    /// Another key of this phone's: every machine gets a connection anew, as one
    /// that is reached as somebody else, but one that waits for its host key, which
    /// was asked for no login.
    @Test func aNewKeyGivesEveryMachineAConnectionAnew() {
        var state = Self.listed(.open, .failed(.unknownHostKey(.golden)))
        let effects = mobileReduce(state: &state, action: .machines(.makeNewKey))

        #expect(Self.ofConnections(effects) == [.connections(.end(connection: 1)), .connections(.keep(Self.request(3)))])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 3))
        #expect(state.connections.records[Self.two]?.number == 2)

        // Once the key is there, the machine is asked with it.
        let made = mobileReduce(state: &state, action: .machines(.keyMade(.found("another line"))))

        #expect(Self.ofConnections(made) == [Self.asks(Self.one)])
    }

    @Test func withoutAKeyNoConnectionIsAskedFor() {
        var state = Self.listed()

        state.machines.phoneKey = .awaited
        state.presence = .notYet

        var effects = mobileReduce(state: &state, action: .becameActive(at: Self.start))

        #expect(Self.ofConnections(effects) == [.connections(.there)])
        #expect(state.connections.records[Self.one]?.phase == .idle)

        state.machines.phoneKey = .unusable
        effects = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))

        #expect(state.connections.records[Self.one]?.phase == .withoutKey)
        #expect(Self.ofConnections(effects) == [.connections(.goAhead(connection: 1))])
    }

    // MARK: A host key

    /// A host key the person trusts lets every machine that waits for it at its
    /// place go on.
    @Test func aTrustedHostKeyLetsTheMachinesAtItsPlaceGoOn() {
        var state = Self.listed(.failed(.unknownHostKey(.golden)), .failed(.unknownHostKey(.golden)))

        state.machines.records.append(.sample(3, name: "Workshop as root", user: "root"))
        state.connections.records[Bench.machineID(3)] = Self.record(3, .failed(.unknownHostKey(.golden)))

        let question = HostKeyQuestion(machine: Self.one, showing: SSHHostKey.golden.line)
        let effects = mobileReduce(state: &state, action: .connections(.trust(question)))

        #expect(state.machines.hosts == [KnownHost(host: "workshop.example", port: 22, key: SSHHostKey.golden.line)])
        #expect(Self.ofConnections(effects) == [
            .connections(.goAhead(connection: 1)), .connections(.goAhead(connection: 3)),
            Self.asks(Self.one), Self.asks(Bench.machineID(3)),
        ])
        #expect(state.connections.records[Self.two] == Self.record(2, .failed(.unknownHostKey(.golden))))
    }

    /// A machine whose try was under way without a host key when the key was
    /// trusted through another at its place: once that try fails for want of the
    /// key, it is made again with it, in the same pass.
    @Test func aTryThatFailedForWantOfAKeyTrustedMeanwhileIsMadeAgainAtOnce() {
        var state = Self.listed(.trying)

        state.machines.hosts = [KnownHost(host: "workshop.example", port: 22, key: SSHHostKey.golden.line)]

        let effects = mobileReduce(state: &state, action: reported(.failed(.unknownHostKey(.golden))))

        #expect(effects == [.connections(.goAhead(connection: 1)), Self.asks(Self.one)])
        #expect(state.connections.records[Self.one]?.waitsFor == nil)
    }
}
