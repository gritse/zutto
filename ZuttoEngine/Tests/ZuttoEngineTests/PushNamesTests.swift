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

    /// The first was told, so the second is told to stop, also when nobody knows that it was
    /// ever told.
    @Test func behindANameThatWasToldTheSecondIsToldToStop() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        play.disconnect(Self.home.id)
        play.connect(Self.away.id, catalog: "C")

        #expect(play.words(to: Self.away.id) == [Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: Self.phones(play)[1]))

        play.reply(Self.away.id)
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

    /// The agent forgot what it was told under the first name long ago.
    @Test func aFirstNameThatWasToldLongAgoCountsNoMore() {
        var play = Self.known()

        play.connect(Self.home.id, catalog: "C")
        play.reply(Self.home.id)
        play.reply(Self.home.id)
        play.disconnect(Self.home.id)
        play.now += PushState.toldLimit
        play.leave()
        play.comeBack()
        play.connect(Self.away.id, catalog: "C")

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

        // And the second alone, while the first still is the one that tells.
        play.disconnect(Self.home.id)
        #expect(Self.needsYou(play) == [Self.home.id: 2, Self.away.id: 0])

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

    /// An agent as a real one is, about its phones: it takes them and forgets them.
    private struct Agent {
        var phones: Set<String> = []

        mutating func take(_ request: CatalogRequest) {
            guard let phone = request.push?.phone else {
                return
            }

            if request.ask == PushNamesTests.subscribe {
                phones.insert(phone)
            } else {
                phones.remove(phone)
            }
        }
    }

    /// The names come and go in any order, answers are lost with their connections, the app ends
    /// and starts again. Whenever everything was answered and a name is connected, the agent
    /// tells this phone exactly once; and keys go only where they belong.
    @Test(arguments: 1...300)
    func theAgentTellsOnceWhateverHappens(seed: UInt64) {
        var random = Seeded(state: seed)
        var play = Self.known()
        var agent = Agent()
        var heard = 0
        var connected: Set<Machine.ID> = []
        var unanswered: [Machine.ID: [CatalogRequest]] = [:]

        func hear() {
            for (machine, request) in play.told[heard...] {
                if request.ask == Self.subscribe {
                    #expect(request.push?.phone == play.shared.machines.first { $0.machine == machine.rawValue }?.phone.uuidString)
                }

                // Now and then the connection goes before it arrives.
                if connected.contains(machine), Int.random(in: 0..<8, using: &random) > 0 {
                    agent.take(request)
                }

                unanswered[machine, default: []].append(request)
            }

            heard = play.told.count
        }

        func answer(_ id: Machine.ID) {
            guard let request = unanswered[id]?.first else {
                return
            }

            unanswered[id]?.removeFirst()

            // An answer says that it arrived.
            agent.take(request)
            play.send(.catalog(.replied(id.catalog, .push(id: request.id, CatalogPushReport(), revision: 1))))
            hear()
        }

        for _ in 0..<60 {
            let id = [Self.home.id, Self.away.id].randomElement(using: &random)!

            switch Int.random(in: 0..<10, using: &random) {
            case 0..<3:
                if connected.insert(id).inserted {
                    play.connect(id, catalog: "C")
                }

            case 3..<5:
                if connected.remove(id) != nil {
                    unanswered[id] = nil
                    play.disconnect(id)
                }

            case 5:
                connected = []
                unanswered = [:]
                play.restart()
                play.send(.savedListsRead([
                    Self.home.id: SavedList(catalog: Catalog(id: "C", revision: 1)),
                    Self.away.id: SavedList(catalog: Catalog(id: "C", revision: 1)),
                ]))

            default:
                answer(id)
            }

            hear()

            if Int.random(in: 0..<4, using: &random) == 0 {
                while let id = unanswered.first(where: { !$0.value.isEmpty })?.key {
                    answer(id)
                }

                if !connected.isEmpty {
                    #expect(agent.phones.count == 1, "seed \(seed): the agent tells \(agent.phones.count) times")
                }
            }
        }
    }
}
