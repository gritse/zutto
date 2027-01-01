//
//  PushNamesTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoPush

/// One computer that is listed under two names, as at home and away from it. Its agent is to
/// tell this phone once, under whichever name it can be reached, and the icon counts it once.
struct PushNamesTests {
    private static let home = MachineRecord.sample(1, name: "Home", host: "studio.local")
    private static let away = MachineRecord.sample(2, name: "Away", host: "studio.example")

    private static let subscribe = "push_subscribe"
    private static let unsubscribe = "push_unsubscribe"

    private static func phones(_ play: PlayedPush) -> [String] {
        play.shared.machines.map(\.phone.uuidString)
    }

    private static func states(_ play: PlayedPush) -> [NotifyingMachine.State] {
        play.notifications.machines.map(\.state)
    }

    /// Both names are known to be one computer, and neither is connected.
    private static func known() -> PlayedPush {
        var play = PlayedPush.on(machines: [home, away])
        let list = SavedList(catalog: Catalog(id: "C", revision: 1))

        play.send(.savedListsRead([home.id: list, away.id: list]))

        return play
    }

    /// Both are connected, and the first was told: the second is told to stop, also when nobody
    /// knows that it was ever told.
    @Test func behindANameThatTellsTheSecondIsToldToStop() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        play.connect(Self.away.id, catalog: "C")

        #expect(play.words(to: Self.away.id) == [Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[1]))

        play.reply(Self.away.id)
        #expect(Self.states(play) == [.on, .sameAs(name: "Home")])
    }

    /// Away from home the second tells, though the first was told before: only so does the agent
    /// hear what the person wants since.
    @Test func awayFromHomeTheSecondTellsWhatIsWantedNow() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        play.disconnect(Self.home.id)
        play.told = []
        play.send(.tell(of: ["blocked", "error"]))
        play.connect(Self.away.id, catalog: "C")

        #expect(play.words(to: Self.away.id) == [Self.subscribe])
        #expect(play.told.last?.request.push?.states == ["blocked", "error"])

        play.reply(Self.away.id)
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[0]))
        #expect(Self.states(play) == [.sameAs(name: "Away"), .on])

        // Home again, it changes back.
        play.reply(Self.away.id)
        play.disconnect(Self.away.id)
        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        #expect(Self.states(play) == [.on, .sameAs(name: "Home")])
    }

    /// Away from home only the second is reached, and the computer would tell nobody.
    @Test func aSecondNameTellsWhileTheFirstWasNeverReached() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        #expect(play.words(to: Self.away.id) == [Self.subscribe])

        // With keys of its own: whoever answers there gets them.
        #expect(play.told.last?.request.push?.phone == Self.phones(play)[1])
        #expect(play.told.last?.request.push?.secret == play.shared.machines[1].secret.text)

        play.reply(Self.away.id)
        #expect(Self.states(play) == [.sameAs(name: "Away"), .on])

        // The first may have been taken with an answer that was lost. Of its keys nothing is said.
        #expect(play.words(to: Self.away.id) == [Self.subscribe, Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[0]))
    }

    /// Home again, the first is told, and has the agent forget the second, which is away.
    @Test func theFirstNameTakesOverWhileTheSecondIsAway() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.reply(Self.away.id)
        play.disconnect(Self.away.id)
        play.told = []
        play.connect(Self.home.id, catalog: "C")
        #expect(play.words(to: Self.home.id) == [Self.subscribe])
        #expect(Self.states(play) == [.sameAs(name: "Away"), .on], "until the first is told the second tells")

        play.reply(Self.home.id)
        #expect(play.words(to: Self.home.id) == [Self.subscribe, Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[1]))

        play.reply(Self.home.id)
        #expect(play.told.count == 2)
        #expect(Self.states(play) == [.on, .sameAs(name: "Home")])

        // And on each connection once.
        play.disconnect(Self.home.id)
        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        #expect(play.words(to: Self.home.id) == [Self.subscribe, Self.unsubscribe, Self.subscribe, Self.unsubscribe])
    }

    /// Both are reached: the second goes on until the first took this phone.
    @Test func theSecondStopsOnlyOnceTheFirstWasTold() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.reply(Self.away.id)
        play.told = []
        play.connect(Self.home.id, catalog: "C")
        #expect(play.words(to: Self.away.id).isEmpty)

        play.reply(Self.home.id)
        #expect(play.words(to: Self.away.id) == [Self.unsubscribe])
    }

    /// The first is being told, and the second waits for how that goes.
    @Test func bothConnectedAtOnceOnlyTheFirstIsTold() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.connect(Self.away.id, catalog: "C")
        #expect(play.words(to: Self.away.id).isEmpty)

        // Its connection goes before the answer: the second takes over.
        play.disconnect(Self.home.id)
        #expect(play.words(to: Self.away.id) == [Self.subscribe])
    }

    /// The word to forget the first name was under way over the second's connection as the first
    /// was connected and told: whichever arrives last, the first is told again.
    @Test func aWordThatArrivesLateDoesNotSilenceTheFirst() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.told = [(Self.away.id, .pushUnsubscribe(id: CatalogOwnID.pushUnsubscribe, phone: Self.phones(play)[0]))]
        play.reply(Self.away.id)

        #expect(play.words(to: Self.home.id) == [Self.subscribe])
    }

    /// The same, and the second's connection goes before the answer to that word. The agent may
    /// have heard it after the first was told, and would tell nobody while the first is connected.
    @Test func aWordThatIsNeverAnsweredDoesNotSilenceTheFirst() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[0]))
        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.told = []
        play.disconnect(Self.away.id)
        #expect(play.words(to: Self.home.id) == [Self.subscribe])

        play.reply(Self.home.id)
        play.reply(Self.home.id)
        #expect(play.words(to: Self.home.id) == [Self.subscribe, Self.unsubscribe], "and then it is done")
        #expect(Self.states(play) == [.on, .sameAs(name: "Home")])
    }

    /// Or it is removed from the list, which ends its connection.
    @Test func aWordOfANameThatIsRemovedDoesNotSilenceTheFirst() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.told = []
        play.send(.machines(.remove(Self.away.id)))

        #expect(play.words(to: Self.home.id) == [Self.subscribe])
    }

    /// The word to forget the first is answered only after the first was told to tell, and went:
    /// the agent may have taken it behind that word, and would tell under both names.
    @Test func aFirstNameThatWasToldSinceDoesNotCountAsEnded() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.connect(Self.home.id, catalog: "C")
        #expect(play.words(to: Self.home.id) == [Self.subscribe])
        play.disconnect(Self.home.id)
        #expect(play.words(to: Self.away.id) == [Self.subscribe, Self.unsubscribe])

        play.reply(Self.away.id)
        #expect(play.words(to: Self.away.id) == [Self.subscribe, Self.unsubscribe, Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[0]))

        play.reply(Self.away.id)
        #expect(play.words(to: Self.away.id).count == 3, "and then it is done")
    }

    /// The first is reached for a moment, and goes before it answers: the agent may have it now,
    /// though it was told before to forget it.
    @Test func aFirstNameThatWasTakenWithoutAnAnswerIsEndedAgain() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.away.id)
        play.reply(Self.away.id)
        play.connect(Self.home.id, catalog: "C")
        play.told = []
        play.disconnect(Self.home.id)

        #expect(play.words(to: Self.away.id) == [Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[0]))
    }

    @Test func whenTheFirstNameIsRemovedTheSecondTells() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.connect(Self.away.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.away.id)
        #expect(play.words(to: Self.away.id) == [Self.unsubscribe])

        play.send(.machines(.remove(Self.home.id)))
        #expect(play.words(to: Self.away.id) == [Self.unsubscribe, Self.subscribe])
    }

    // MARK: The number on the icon

    private static let sessions = (1...3).map { "A0000000-0000-4000-8000-00000000000\($0)" }

    /// What the lists say, by the machines' names, as `Showing` tells it.
    private static func needsYou(_ play: PlayedPush) -> [Machine.ID: Int] {
        var maker = ShownMaker()

        return maker.make(play.state).shown.needsYou
    }

    /// It counts under the name that tells: its messages say the number of that one.
    @Test func theNumberIsTheTellingNamesAndTheOtherHasNone() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C", sessions: Self.sessions, needing: Set(Self.sessions[1...]))
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        #expect(Self.needsYou(play) == [Self.home.id: 2, Self.away.id: 0])

        // Both are connected.
        play.connect(Self.away.id, catalog: "C", sessions: Self.sessions, needing: Set(Self.sessions[1...]))
        #expect(Self.needsYou(play) == [Self.home.id: 2, Self.away.id: 0])

        // And the second alone: until its agent took it, the first still is the one that tells.
        play.disconnect(Self.home.id)
        #expect(Self.needsYou(play) == [Self.home.id: 2, Self.away.id: 0])

        play.reply(Self.away.id)
        play.reply(Self.away.id)
        #expect(Self.needsYou(play) == [Self.home.id: 0, Self.away.id: 2])

        play.disconnect(Self.away.id)
        #expect(Self.needsYou(play).isEmpty)
    }

    @Test func aSecondNameThatTellsHasTheNumber() {
        var play = Self.known()

        play.connect(Self.away.id, catalog: "C", sessions: Self.sessions, needing: [Self.sessions[0]])
        play.reply(Self.away.id)
        #expect(Self.needsYou(play) == [Self.home.id: 0, Self.away.id: 1])
    }

    @Test func machinesThatAreNotOneCountEach() {
        var play = PlayedPush.on(machines: [Self.home, Self.away])

        play.connect(Self.home.id, sessions: Self.sessions, needing: [Self.sessions[0]])
        play.connect(Self.away.id, sessions: Self.sessions, needing: Set(Self.sessions))
        #expect(Self.needsYou(play) == [Self.home.id: 1, Self.away.id: 3])
    }

    // MARK: Whatever happens

    /// An agent as a real one is, about its phones: it takes them with what each wants, and
    /// forgets them.
    private struct Agent {
        var phones: [String: [String]] = [:]

        mutating func take(_ request: CatalogRequest) {
            guard let push = request.push, let phone = push.phone else {
                return
            }

            phones[phone] = request.ask == PushNamesTests.subscribe ? push.states : nil
        }
    }

    /// When the agent takes what a connection still carried as it went.
    enum Late: CaseIterable {
        /// Before it takes anything else, or never.
        case atOnce

        /// At any time, also behind what this phone said since.
        case atAnyTime
    }

    /// The names come and go in any order, and one of them for good; answers are lost with their
    /// connections, words arrive late, when their connection is gone and nobody hears an answer, the
    /// agent forgets the phone, the person wants something else, the app ends and starts again.
    /// Whenever everything was answered and a name was connected since the last of what nobody can
    /// know, the agent tells this phone exactly once, and what the person wants now; and keys go only
    /// where they belong.
    ///
    /// Nobody can know that the agent forgot the phone, nor that it took a word after what was said
    /// behind the end of its connection.
    @Test(arguments: Late.allCases)
    func theAgentTellsOnceWhateverHappens(late: Late) {
        for seed in Self.seeds {
            if let wrong = Self.course(seed, late) {
                Issue.record("seed \(seed): \(wrong)")
            }
        }
    }

    /// The last ones met two faults that one course in a thousand does: a name that was ended by a
    /// word without an answer, and one that counted as ended though it was told to tell since.
    private static let seeds = Array(1...300) + [773, 1096, 2469]

    /// One course of 80 things that happen.
    ///
    /// - Parameter isStrict: Whether the phone has to know also what it cannot: that a word was
    ///   taken behind what was said since.
    /// - Returns: What was wrong first.
    static func course(_ seed: Int, _ lateness: Late, isStrict: Bool = false) -> String? {
        var random = Seeded(state: UInt64(seed))
        var play = known()
        var agent = Agent()
        var heard = 0
        var listed = [home.id, away.id]
        var connected: Set<Machine.ID> = []
        var wrong: String?

        /// What each connection carries, and whether the agent has it yet.
        var underWay: [Machine.ID: [(request: CatalogRequest, hasArrived: Bool)]] = [:]

        /// What a connection still carried as it went: it arrives at any time, or never.
        var late: [CatalogRequest] = []

        /// Whether a name was connected since something happened that this phone cannot know.
        var isSettled = true

        func hear() {
            for (machine, request) in play.told[heard...] {
                if request.ask == subscribe, request.push?.phone != play.shared.machines.first(where: { $0.machine == machine.rawValue })?.phone.uuidString {
                    wrong = wrong ?? "keys went where they do not belong"
                }

                underWay[machine, default: []].append((request, false))
            }

            heard = play.told.count
        }

        /// One connection keeps the order of what it carries.
        func arrive(_ id: Machine.ID) {
            guard let index = underWay[id]?.firstIndex(where: { !$0.hasArrived }) else {
                return
            }

            underWay[id]?[index].hasArrived = true
            agent.take(underWay[id]![index].request)
        }

        func answer(_ id: Machine.ID) {
            guard let first = underWay[id]?.first else {
                return
            }

            if !first.hasArrived {
                arrive(id)
            }

            underWay[id]?.removeFirst()
            play.send(.catalog(.replied(id.catalog, .push(id: first.request.id, CatalogPushReport(), revision: 1))))
            hear()
        }

        func lose(_ id: Machine.ID) {
            switch lateness {
            case .atOnce:
                for _ in 0..<Int.random(in: 0...2, using: &random) {
                    arrive(id)
                }

            case .atAnyTime:
                late += underWay[id, default: []].filter { !$0.hasArrived }.map(\.request)
            }

            underWay[id] = nil
        }

        for _ in 0..<80 {
            let id = listed.randomElement(using: &random)!

            switch Int.random(in: 0..<17, using: &random) {
            case 0..<4:
                if connected.insert(id).inserted {
                    isSettled = isSettled || connected.count == 1
                    play.connect(id, catalog: "C")
                }

            case 4..<7:
                if connected.remove(id) != nil {
                    lose(id)
                    play.disconnect(id)
                }

            case 7:
                for id in listed where connected.contains(id) {
                    lose(id)
                }

                connected = []
                play.restart()
                play.send(.savedListsRead(Dictionary(uniqueKeysWithValues: listed.map { ($0, SavedList(catalog: Catalog(id: "C", revision: 1))) })))

            case 8:
                if !late.isEmpty {
                    agent.take(late.removeFirst())
                    isSettled = isStrict && isSettled
                }

            case 9:
                late = []

            case 10:
                if Int.random(in: 0..<4, using: &random) == 0 {
                    agent.phones = [:]
                    isSettled = false
                }

            case 11:
                play.send(.tell(of: [["blocked"], ["blocked", "error"], ["blocked", "done"]].randomElement(using: &random)!))

            case 12, 13:
                arrive(id)

            case 14:
                if listed.count == 2, Int.random(in: 0..<8, using: &random) == 0 {
                    if connected.remove(id) != nil {
                        lose(id)
                    }

                    listed.removeAll { $0 == id }
                    play.send(.machines(.remove(id)))
                }

            default:
                answer(id)
            }

            hear()

            guard Int.random(in: 0..<4, using: &random) == 0 else {
                continue
            }

            // In the list's order, so that a seed is one course.
            while let id = listed.first(where: { underWay[$0]?.isEmpty == false }) {
                answer(id)
            }

            guard !connected.isEmpty, isSettled else {
                continue
            }

            // Under a name that was removed nothing arrives any more: the server knows it no more.
            let phones = Set(play.shared.machines.map(\.phone.uuidString))
            let tells = agent.phones.filter { phones.contains($0.key) }

            if tells.count != 1 {
                wrong = wrong ?? "the agent tells \(tells.count) times"
            } else if tells.values.first != play.state.push.states {
                wrong = wrong ?? "the agent tells what was wanted before"
            }
        }

        return wrong
    }
}
