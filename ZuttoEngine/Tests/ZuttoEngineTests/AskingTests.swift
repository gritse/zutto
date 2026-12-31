//
//  AskingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// Who asks for a machine's connection, as whole states and effects: the engine
/// asks for none itself, and has whoever follows the machine's agent ask, by one
/// table of where the shared library's part of the state is with the machine. And
/// what is kept from that part: an answer that is no trouble of the machine's.
nonisolated struct AskingTests {
    private static let one = Bench.machineID(1)
    private static let machine = one.catalog
    private static let start = ContinuousClock.now

    /// Where the shared library's part is with the machine.
    enum Followed: String, Sendable, CaseIterable, CustomTestStringConvertible {
        case notYet, left, connecting, reconnecting, unreachable, waitingForThePerson, ready

        var testDescription: String {
            rawValue
        }

        /// The machine's catalog in this situation, or `nil` for none yet.
        var catalog: MachineCatalog? {
            var catalog = MachineCatalog()

            catalog.mirror = Catalog(id: "C", revision: 3)
            catalog.retries = 4
            catalog.pending = [7: .rename(id: 7, session: "S", to: "a name")]

            switch self {
            case .notYet:
                return nil

            case .left:
                catalog.isLeft = true
                catalog.pending = [:]
                catalog.retries = 0

            case .connecting:
                break

            case .reconnecting:
                catalog.phase = .reconnecting(.notReached("noAnswer"))

            case .unreachable:
                catalog.phase = .unreachable(.notInstalled)

            case .waitingForThePerson:
                catalog.phase = .unreachable(.needsThePerson("loginRefused"))

            case .ready:
                catalog.phase = .ready
            }

            return catalog
        }
    }

    /// One machine with a connection that nothing is wrong with, a key, the app in
    /// front, and its agent followed so far.
    private static func state(_ followed: Followed, phase: ConnectionPhase = .idle, isOwed: Bool = false) -> MobileState {
        var state = MobileState()

        state.push.client.isSilent = true

        // What tells the phone of its machines was read: nobody wants to be told.
        _ = mobileReduce(state: &state, action: .push(.fileRead(.missing)))
        _ = mobileReduce(state: &state, action: .push(.keysRead(.missing)))

        state.machines.records = [.sample(1)]
        state.machines.phoneKey = .ready(line: "a line")
        state.machines.installation = "this run"
        state.connections.numbered = 1
        state.connections.records = [one: ConnectionRecord(number: 1, phase: phase, owesATry: isOwed)]
        state.presence = .there
        state.catalog = CatalogState(machines: followed.catalog.map { [machine: $0] } ?? [:], zutto: "this run")

        return state
    }

    private static func ofTheAgents(_ effects: [MobileEffect]) -> [CatalogEffect] {
        effects.compactMap { effect in
            if case .catalog(let effect) = effect {
                return effect
            }

            return nil
        }
    }

    // MARK: The table

    struct Row: Sendable, CustomTestStringConvertible {
        let followed: Followed
        var isOwed = false
        var onThePersonsWord = false

        /// What whoever follows the agent is to do, and where the shared library's
        /// part is with the machine afterwards.
        let effects: [CatalogEffect]
        let phase: CatalogPhase

        var testDescription: String {
            "\(followed), \(onThePersonsWord ? "on the person's word" : isOwed ? "by itself, a try owed" : "by itself")"
        }
    }

    private static let connect = CatalogEffect.connect(machine)
    private static let notReached = CatalogPhase.reconnecting(.notReached("noAnswer"))
    private static let missing = CatalogPhase.unreachable(.notInstalled)
    private static let refused = CatalogPhase.unreachable(.needsThePerson("loginRefused"))

    /// The table of asking, row by row.
    @Test(arguments: [
        Row(followed: .notYet, effects: [connect], phase: .connecting),
        Row(followed: .notYet, isOwed: true, effects: [connect], phase: .connecting),
        Row(followed: .notYet, onThePersonsWord: true, effects: [connect], phase: .connecting),

        Row(followed: .left, effects: [connect], phase: .connecting),
        Row(followed: .left, isOwed: true, effects: [connect], phase: .connecting),
        Row(followed: .left, onThePersonsWord: true, effects: [connect], phase: .connecting),

        Row(followed: .connecting, effects: [], phase: .connecting),
        Row(followed: .connecting, isOwed: true, effects: [connect], phase: .connecting),
        Row(followed: .connecting, onThePersonsWord: true, effects: [connect], phase: .connecting),

        // It waits for its own next try. The try it is owed is that one, come due.
        Row(followed: .reconnecting, effects: [], phase: notReached),
        Row(followed: .reconnecting, isOwed: true, effects: [connect], phase: notReached),
        Row(followed: .reconnecting, onThePersonsWord: true, effects: [connect], phase: .connecting),

        // It waits for the person.
        Row(followed: .unreachable, effects: [], phase: missing),
        Row(followed: .unreachable, isOwed: true, effects: [connect], phase: .connecting),
        Row(followed: .unreachable, onThePersonsWord: true, effects: [connect], phase: .connecting),
        Row(followed: .waitingForThePerson, effects: [], phase: refused),
        Row(followed: .waitingForThePerson, isOwed: true, effects: [connect], phase: .connecting),
        Row(followed: .waitingForThePerson, onThePersonsWord: true, effects: [connect], phase: .connecting),

        // Followed, and its link went a moment ago, of which the follower has not heard: the person's
        // try connects anew at once.
        Row(followed: .ready, effects: [], phase: .ready),
        Row(followed: .ready, isOwed: true, effects: [], phase: .ready),
        Row(followed: .ready, onThePersonsWord: true, effects: [.disconnect(machine), connect], phase: .connecting),
    ])
    func aMachineThatMayBeAskedIsAskedByWhoeverFollowsItsAgent(row: Row) {
        var state = Self.state(row.followed, isOwed: row.isOwed)
        let before = state.catalog?.machines[Self.machine]

        // By itself a machine is handed up when its hold's moment has come; on the person's word, when
        // they ask.
        let action = row.onThePersonsWord
            ? MobileAction.connections(.tryAgain(Self.one))
            : .connections(.reported(Self.one, connection: 1, .pauseOver, at: Self.start))

        let effects = mobileReduce(state: &state, action: action)
        let after = state.catalog?.machines[Self.machine]

        #expect(Self.ofTheAgents(effects) == row.effects)
        #expect(after?.phase == row.phase)
        #expect(after?.isLeft == false)

        // What is owed is owed no more, whatever came of it.
        #expect(state.connections.records[Self.one]?.owesATry == false)

        // What the machine showed stays, in every row.
        #expect(after?.mirror == (row.followed == .notYet ? nil : Catalog(id: "C", revision: 3)))

        // The try that came due while it could not be made is no new beginning: the tries are counted on,
        // and what was asked of the agent is asked again with the same ids. The person's try counts anew.
        if row.followed == .reconnecting {
            #expect(after?.retries == (row.onThePersonsWord ? 0 : 4))
            #expect(after?.pending == before?.pending)
        }
    }

    /// A machine that may not be asked is handed to nobody: while the app is away,
    /// while this phone has no key, and by itself while it is held back or keeps a
    /// trouble for the person.
    @Test(arguments: ["away", "no key", "held back", "a kept trouble"])
    func aMachineThatMayNotBeAskedIsNot(why: String) {
        var state = Self.state(.reconnecting, isOwed: true)
        var now = Self.start

        switch why {
        case "away":
            state.presence = .away

        case "no key":
            state.machines.phoneKey = .awaited

        case "held back":
            state.connections.records[Self.one]?.loginNotTakenAt = Self.start
            now = Self.start + .seconds(59)

        default:
            state.connections.records[Self.one]?.phase = .failed(.unknownHostKey(.golden))
            state.connections.records[Self.one]?.waitsFor = .unknownHostKey(.golden)
        }

        let before = state.catalog

        #expect(mobileReduce(state: &state, action: .connections(.reported(Self.one, connection: 1, .pauseOver, at: now))).isEmpty)
        #expect(mobileReduce(state: &state, action: .networkChanged(at: now)) == (why == "away" ? [] : [.presence(.tellOfTheNetwork)]))
        #expect(state.catalog == before)

        // The try stays owed.
        #expect(state.connections.records[Self.one]?.owesATry == true)
    }

    /// The link that is there is proven on the person's word, whatever its agent
    /// says, and an agent that is not reached is tried beside it. One that is
    /// followed over it is left as it is.
    @Test(arguments: [Followed.ready, .connecting, .reconnecting, .unreachable])
    func onThePersonsWordALinkIsProvenAndTheAgentTried(followed: Followed) {
        var state = Self.state(followed, phase: .open)
        let effects = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))

        #expect(effects == [.connections(.prove(connection: 1))] + (followed == .ready ? [] : [.catalog(Self.connect)]))
    }

    /// Every go-ahead has the agent's follower told beside it: otherwise it would
    /// go on saying that the machine waits for the person while the connection
    /// would open.
    @Test(arguments: [SSHTrouble.loginRefused, .unknownHostKey(.golden), .otherHostKey(shown: .golden, kept: .golden), .notSSH, .keyCannotSign])
    func everyGoAheadHasATryOfTheAgentsBesideIt(trouble: SSHTrouble) {
        var state = Self.state(.waitingForThePerson, phase: .failed(trouble))

        state.connections.records[Self.one]?.waitsFor = trouble

        let effects = mobileReduce(state: &state, action: .connections(.tryAgain(Self.one)))

        #expect(effects == [.connections(.goAhead(connection: 1)), .catalog(Self.connect)])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, letsATryThrough: true))
    }

    /// The person's go-ahead while this phone has no key lets go of the trouble and
    /// asks nothing: the try is owed, and made once the key is there, though the
    /// agent's follower still says that the machine waits for the person.
    @Test func aGoAheadWithoutAKeyIsOwedUntilTheKeyIsThere() {
        var state = Self.state(.waitingForThePerson, phase: .failed(.loginRefused))

        state.connections.records[Self.one]?.waitsFor = .loginRefused
        state.machines.phoneKey = .making

        #expect(mobileReduce(state: &state, action: .connections(.tryAgain(Self.one))) == [.connections(.goAhead(connection: 1))])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, owesATry: true))
        #expect(state.catalog?.machines[Self.machine]?.phase == Self.refused)

        let made = mobileReduce(state: &state, action: .machines(.keyMade(.found("a line"))))

        #expect(Self.ofTheAgents(made) == [Self.connect])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1))
    }

    /// A machine that takes a login it had refused, as whoever else asked had it
    /// made, has its agent tried at once: the follower was told that the machine
    /// waits for the person.
    @Test func aLoginTakenAfterARefusalHasTheAgentTried() {
        var state = Self.state(.waitingForThePerson, phase: .trying)

        state.connections.records[Self.one]?.waitsFor = .loginRefused

        let effects = mobileReduce(state: &state, action: .connections(.reported(Self.one, connection: 1, .opened, at: Self.start)))

        #expect(effects == [.catalog(Self.connect)])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, phase: .open))
    }

    /// The person sees to what the machine waited for in the moment in which the
    /// agent's follower is still saying that it waits: their try finds the follower
    /// busy, and the follower's word comes after it. That word is not taken: the
    /// connection keeps no such trouble any more, so the try is owed, and made a turn
    /// later, when the follower is done.
    @Test func aWordThatTheWayWaitsForThePersonAfterTheirGoAheadIsOwedATry() {
        var state = Self.state(.connecting, phase: .failed(.loginRefused))

        state.connections.records[Self.one]?.waitsFor = .loginRefused

        // Their try: the follower is told, and is busy.
        #expect(mobileReduce(state: &state, action: .connections(.tryAgain(Self.one))) == [.connections(.goAhead(connection: 1)), .catalog(Self.connect)])

        let late = mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .needsThePerson("loginRefused"))))

        #expect(late == [.askSoon(Self.one)])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.connections.records[Self.one]?.owesATry == true)

        let soon = mobileReduce(state: &state, action: .askNow(Self.one, at: Self.start))

        #expect(soon == [.catalog(Self.connect)])
        #expect(state.connections.records[Self.one]?.owesATry == false)

        // Asked again for nothing, it does nothing.
        #expect(mobileReduce(state: &state, action: .askNow(Self.one, at: Self.start)).isEmpty)
    }

    /// The same word while the connection keeps the trouble is the machine's
    /// standing, as it is while this phone has no key it can use.
    @Test func aWordThatTheWayWaitsForThePersonIsTakenWhileItDoes() {
        var state = Self.state(.connecting, phase: .failed(.loginRefused))

        state.connections.records[Self.one]?.waitsFor = .loginRefused

        #expect(mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .needsThePerson("loginRefused")))).isEmpty)
        #expect(state.catalog?.machines[Self.machine]?.phase == Self.refused)

        state = Self.state(.connecting, phase: .withoutKey)

        #expect(mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .needsThePerson("phoneKeyUnusable")))).isEmpty)
        #expect(state.catalog?.machines[Self.machine]?.phase == .unreachable(.needsThePerson("phoneKeyUnusable")))
    }

    // MARK: What is no trouble

    /// The words that are no troubles never reach the shared library's part: it
    /// would count a try that failed, wait longer before the next, and after a while
    /// give up what the person asked of the machine. The try is owed in the
    /// machine's record, but for a connection that is over, which owes nothing.
    @Test(arguments: Followed.allCases.filter { $0 != .notYet }, [StandBy.away, .over, .keyAwaited, .heldBack])
    func aWordThatIsNoTroubleLeavesTheAgentsPartAsItIs(followed: Followed, standBy: StandBy) {
        var state = Self.state(followed)
        let before = state.catalog

        #expect(mobileReduce(state: &state, action: .stoodBy(Self.one, standBy)).isEmpty)
        #expect(state.catalog == before)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 1, owesATry: standBy != .over))
    }

    /// Told as the trouble it would read as, the same answer costs what the test
    /// above keeps: a try counted, and what was asked given up after a while.
    @Test func toldAsATroubleTheSameWordWouldCountATryAndGiveUpWhatWasAsked() {
        var catalog = CatalogState(machines: [Self.machine: Followed.reconnecting.catalog ?? MachineCatalog()], zutto: "this run")

        catalog.machines[Self.machine]?.retries = 8

        let changes = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .notReached(StandBy.heldBack.rawValue)))

        #expect(catalog.machines[Self.machine]?.retries == 9)
        #expect(catalog.machines[Self.machine]?.pending.isEmpty == true)
        #expect(changes.effects == [.retryLater(Self.machine, after: .seconds(120))])
    }

    /// Each word is the reason the shared library reads, and only the engine's own
    /// answers are taken for one: what a machine's connection said of a trouble is
    /// never.
    @Test func onlyTheEnginesOwnAnswersAreNoTroubles() {
        #expect(StandBy(.away) == .away)
        #expect(StandBy(.connectionOver) == .over)
        #expect(StandBy(.phoneKeyAwaited) == .keyAwaited)
        #expect(StandBy(.heldBack) == .heldBack)
        #expect(StandBy.allWords == ["away", "connectionOver", "phoneKeyAwaited", "heldBack"])

        for trouble in [SSHTrouble.offline, .noAnswer, .refused, .tooSlow, .loginRefused, .keyCannotSign, .ended(.machineClosed), .cancelled, .channelRefused] {
            #expect(StandBy(SessionLaunchError(trouble)) == nil, "\(trouble)")
        }

        #expect(StandBy(.linkGone) == nil)
        #expect(StandBy(.phoneKeyUnusable) == nil)
        #expect(StandBy(.sessionsRefused) == nil)
        #expect(StandBy(.needsThePerson(reason: "away")) == nil)
    }

    // MARK: Leaving and returning

    /// Leaving, in its order: the system's time, the connections' owner told that
    /// the app is away, each agent let go of, and then the links closed. What an
    /// agent showed stays, what was asked of it is given up, and one whose way waits
    /// for the person is left as it is. The list of a machine that told one is kept.
    @Test(arguments: Followed.allCases)
    func leavingLetsGoOfEachAgentBetweenAwayAndTheLinksClosing(followed: Followed) {
        var state = Self.state(followed, phase: followed == .ready ? .open : .idle)
        let effects = mobileReduce(state: &state, action: .enteredBackground)
        // One that was left already is not let go of twice.
        let left: [MobileEffect] = followed == .notYet || followed == .left ? [] : [.catalog(.disconnect(Self.machine))]

        let after = state.catalog?.machines[Self.machine]
        let kept = after.flatMap { SavedList($0, directories: [:]) }
        let saving = kept.map { [MobileEffect.lists(.write(Self.one, $0))] } ?? []

        #expect(effects == [.presence(.holdBackgroundTime), .connections(.away)] + left + [.connections(.closeLinks)] + saving)
        #expect(state.savedLists[Self.one] == kept)

        switch followed {
        case .notYet:
            #expect(after == nil)

        case .waitingForThePerson:
            #expect(after == followed.catalog)

        case .left, .connecting, .reconnecting, .unreachable, .ready:
            #expect(after?.phase == .connecting)
            #expect(after?.isLeft == true)
            #expect(after?.pending.isEmpty == true)
            #expect(after?.mirror == Catalog(id: "C", revision: 3))
        }

        // Told again, it left once.
        #expect(mobileReduce(state: &state, action: .enteredBackground).isEmpty)
    }

    /// Returning: the connections' owner is told that the app is there before any
    /// agent is returned to, which is before anything connects. The list keeps what
    /// it showed, and a machine that waits for the person waits on.
    @Test(arguments: Followed.allCases)
    func returningTellsEachAgentBeforeAnythingConnects(followed: Followed) {
        var state = Self.state(followed)

        if followed == .waitingForThePerson {
            state.connections.records[Self.one]?.phase = .failed(.unknownHostKey(.golden))
            state.connections.records[Self.one]?.waitsFor = .unknownHostKey(.golden)
        }

        _ = mobileReduce(state: &state, action: .enteredBackground)

        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(600)))
        let asked: [MobileEffect] = followed == .waitingForThePerson ? [] : [.catalog(Self.connect)]

        #expect(returning == [.connections(.there)] + asked)
        #expect(state.catalog?.machines[Self.machine]?.isLeft == false)
        #expect(state.catalog?.machines[Self.machine]?.phase == (followed == .waitingForThePerson ? Self.refused : .connecting))
        #expect(state.catalog?.machines[Self.machine]?.mirror == (followed == .notYet ? nil : Catalog(id: "C", revision: 3)))

        // Active again, and a return that follows no leaving: nothing for any agent.
        let before = state

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(601))).isEmpty)
        #expect(state == before)
    }

    /// A return asks a machine again that refused the login, once a minute at most:
    /// the engine begins that try itself, as the trouble stays kept through it, and
    /// whoever follows the agent is told to try, as on the person's word, and waits
    /// for it.
    @Test func aReturnThatAsksAgainTellsTheAgentToTry() {
        var state = Self.state(.waitingForThePerson, phase: .failed(.loginRefused))

        state.connections.records[Self.one]?.waitsFor = .loginRefused
        state.connections.records[Self.one]?.loginNotTakenAt = Self.start

        _ = mobileReduce(state: &state, action: .enteredBackground)

        #expect(mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(59))) == [.connections(.there)])

        _ = mobileReduce(state: &state, action: .enteredBackground)

        let returning = mobileReduce(state: &state, action: .becameActive(at: Self.start + .seconds(60)))

        #expect(returning == [.connections(.there), .connections(.askAgain(connection: 1)), .catalog(Self.connect)])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.connections.records[Self.one]?.waitsFor == .loginRefused)
    }

    /// A change of the network in front tells whoever waits by the engine's time,
    /// which tries at once what waits to be tried again; and the shared library's
    /// part takes that as its own waking.
    @Test func aChangeOfTheNetworkIsTheAgentsWaking() {
        var state = Self.state(.reconnecting, phase: .failed(.noAnswer))

        #expect(mobileReduce(state: &state, action: .networkChanged(at: Self.start)) == [.presence(.tellOfTheNetwork)])
        #expect(mobileReduce(state: &state, action: .catalog(.woke(Self.machine))) == [.catalog(Self.connect)])
        #expect(state.catalog?.machines[Self.machine]?.phase == Self.notReached)
        #expect(state.catalog?.machines[Self.machine]?.retries == 0)
    }

    // MARK: A machine that comes, goes and changes

    /// No agent is followed before the keychain said what this run is called to the
    /// sessions: then the shared library's part is made with that id, and every
    /// machine that may be asked is.
    @Test(arguments: [MachinesAction.installationRead(.found("the id")), .installationMade("the id"), .runNamed("the id")])
    func theAgentsAreFollowedOnceTheKeychainSaidWhatThisRunIsCalled(said: MachinesAction) {
        var state = Self.state(.notYet)

        state.catalog = nil
        state.machines.installation = nil
        state.machines.isReadingInstallation = true

        #expect(mobileReduce(state: &state, action: .connections(.tryAgain(Self.one))) == [.connections(.goAhead(connection: 1))])
        #expect(state.catalog == nil)

        let effects = mobileReduce(state: &state, action: .machines(said))

        #expect(Self.ofTheAgents(effects) == [Self.connect])

        // The phone's own: with its longest wait before a machine is tried again.
        var made = CatalogState(ofThePhone: "the id")

        made.machines = [Self.machine: MachineCatalog()]
        #expect(state.catalog == made)
        #expect(state.catalog?.longestWait == CatalogState.phonesLongestWait)

        // What the keychain or anyone says later changes nothing: the id a run began with stays its id.
        let before = state.catalog

        for later in [MachinesAction.runNamed("another id"), .installationRead(.found("another id")), .installationMade("another id")] {
            #expect(mobileReduce(state: &state, action: .machines(later)).isEmpty)
            #expect(state.catalog == before)
        }
    }

    /// A machine that goes has its agent followed no more, and what it told is
    /// forgotten, before its connection ends; what was kept of its list goes too.
    @Test(arguments: Followed.allCases)
    func aMachineThatGoesTakesItsAgentAlong(followed: Followed) {
        var state = Self.state(followed)
        let effects = mobileReduce(state: &state, action: .machines(.remove(Self.one)))
        let ended: [MobileEffect] = followed == .notYet ? [] : [.catalog(.disconnect(Self.machine))]

        #expect(effects.filter { $0 != .machines(.write(.machines([]))) } == ended + [.connections(.end(connection: 1)), .lists(.remove(Self.one))])
        #expect(state.catalog == CatalogState(zutto: "this run"))
    }

    /// A machine that is reached elsewhere or as somebody else may be another
    /// machine, and one of another system has another agent: what was known of it
    /// is dropped, and its agent followed anew. Another name changes nothing.
    @Test(arguments: [
        MachineDraft.sample("Cellar"),
        .sample(host: "cellar.example"),
        .sample(port: "2222"),
        .sample(user: "root"),
        .sample(system: .mac),
    ])
    func aMachineThatIsAnotherNowHasItsAgentFollowedAnew(draft: MachineDraft) {
        var state = Self.state(.ready, phase: .open)
        let before = state.catalog
        let effects = Self.ofTheAgents(mobileReduce(state: &state, action: .machines(.change(Self.one, to: draft))))

        guard draft.name == "Workshop" else {
            #expect(effects.isEmpty)
            #expect(state.catalog == before)

            return
        }

        #expect(effects == [.disconnect(Self.machine), Self.connect])
        #expect(state.catalog == CatalogState(machines: [Self.machine: MachineCatalog()], zutto: "this run"))
    }

    /// Another key of this phone's: each machine's connection is another one, so its
    /// agent is let go of, as when the app is left, and returned to once the key is
    /// there. What it showed stays. One whose way waited for the person is not left
    /// by that, and is tried all the same.
    @Test(arguments: [Followed.ready, .reconnecting, .unreachable, .waitingForThePerson])
    func anotherKeyHasEachAgentLeftAndReturnedTo(followed: Followed) {
        var state = Self.state(followed, phase: followed == .ready ? .open : .failed(.noAnswer))
        let renewing = mobileReduce(state: &state, action: .machines(.makeNewKey))

        #expect(Self.ofTheAgents(renewing) == [.disconnect(Self.machine)])
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 2, owesATry: followed == .waitingForThePerson))
        #expect(state.catalog?.machines[Self.machine]?.mirror == Catalog(id: "C", revision: 3))

        let made = mobileReduce(state: &state, action: .machines(.keyMade(.found("another line"))))

        #expect(Self.ofTheAgents(made) == [Self.connect])
        #expect(state.catalog?.machines[Self.machine]?.phase == .connecting)
        #expect(state.catalog?.machines[Self.machine]?.isLeft == false)
        #expect(state.connections.records[Self.one] == ConnectionRecord(number: 2))
    }
}

nonisolated extension StandBy {
    /// Every word, as whoever asks is told it.
    static let allWords = [StandBy.away, .over, .keyAwaited, .heldBack].map(\.rawValue)
}
