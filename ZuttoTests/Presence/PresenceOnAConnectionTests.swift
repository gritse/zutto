//
//  PresenceOnAConnectionTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The word of who is at the Mac on a connection that is watched (`CatalogHandler`), against
/// a fake agent and time the test moves: the connection is found out as if the word had not
/// been sent, whenever it was, and whatever is answered to it.
@MainActor
struct PresenceOnAConnectionTests {
    private static let machine = CatalogMachine.machine("Work")
    private static let word = MachineCatalog.presence(isSomebodyThere: true, sinceInput: .zero, zutto: "zutto")

    /// How long the heartbeat waits from one look to the next.
    private static let turn = Duration.milliseconds(1250)

    private final class Run {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let timing = FakeRetryTiming()
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(of machine: CatalogMachine = PresenceOnAConnectionTests.machine) {
            handler = CatalogHandler(agent: agent, build: .tests, times: machine == .thisMac ? CatalogHandler.Times() : .listedMachine, timing: timing, machine: machine)
            handler.onAction = { [unowned self] in actions.append($0) }
            agent.answersChanges = false
        }

        /// Connected, its heartbeat and the wait for a good connection under way.
        func connect() async {
            handler.execute(.connect(handler.machine))
            await settle(2)
        }

        func settle(_ waiting: Int) async {
            await waitUntil(timeout: .seconds(30)) { self.timing.waiting == waiting }
            #expect(timing.waiting == waiting)
        }

        /// What was said of the connection, without that it was made.
        var said: [CatalogAction] {
            actions.filter { if case .connected = $0 { false } else { true } }
        }
    }

    /// The network goes, and nothing comes any more: given up after 16.25 seconds, five of
    /// quiet, ten for the `ping` and the turn that finds it, whether a word was sent
    /// into the silence or not, before the `ping` or behind it.
    @Test(arguments: [nil, 0, 1, 2, 3, 4, 5, 8] as [Int?])
    func networkThatGoesIsNoticedAsSoonWithAWordOnItsWay(turnOfTheWord: Int?) async throws {
        let word = try #require(Self.word)
        let run = Run()
        var turns = 0

        run.agent.answersPings = false
        await run.connect()

        while run.handler.isConnecting, turns < 40 {
            if turns == turnOfTheWord {
                run.handler.execute(.send(Self.machine, word))
            }

            run.timing.elapse(Self.turn)
            turns += 1
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 || run.handler.gaveUp }

            if run.handler.gaveUp {
                await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }
            }
        }

        #expect(Self.turn * turns == .milliseconds(16250))
        #expect(run.agent.sent.count { $0 == word } == (turnOfTheWord == nil ? 0 : 1))
        #expect(run.said == [.suspected(Self.machine), .unreachable(Self.machine, .noReply)])
        #expect(run.agent.givenUp == 1)
    }

    /// The Mac slept with a word on its way, as one is sent just before, and the system told
    /// of no wake: the agent is not busy with the word, so the connection is dead after
    /// three seconds and made anew, not proven.
    @Test(arguments: [false, true])
    func wakeWithoutANoticeGivesUpAsDeadWithAWordOnItsWay(isWordOnItsWay: Bool) async throws {
        let word = try #require(Self.word)
        let run = Run()

        run.agent.answersPings = false
        await run.connect()

        if isWordOnItsWay {
            run.handler.execute(.send(Self.machine, word))
        }

        run.timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { run.handler.check != nil }
        await run.settle(3)
        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said == [.suspected(Self.machine)] }
        await run.settle(3)
        run.timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.agent.givenUpAsDead == 1)
        #expect(run.agent.givenUp == 0)
        #expect(run.said.last == .unreachable(Self.machine, .noReply))
    }

    /// Done, refused by an agent that does not know the word, or never answered: the
    /// connection stays, and the window's catalog is as it was.
    @Test(arguments: [machine, .thisMac], [0, 64, nil] as [Int32?])
    func noAnswerToAWordChangesAnything(on machine: CatalogMachine, status: Int32?) async throws {
        let word = try #require(Self.word)
        let run = Run(of: machine)

        await run.connect()
        run.handler.execute(.send(machine, word))

        if let status {
            let answer = CatalogReply(id: word.id, status: status)
            var catalog = CatalogState(machines: [machine: MachineCatalog()])

            catalog.machines[machine]?.phase = .ready

            let before = catalog

            run.agent.reply(answer)
            await waitUntil(timeout: .seconds(30)) { !run.said.isEmpty }
            #expect(run.said == [.replied(machine, answer)])
            _ = catalogReduce(catalog: &catalog, action: .replied(machine, answer))
            #expect(catalog == before)
        }

        // Longer than an answer to a request may take.
        for _ in 0..<40 where !run.handler.gaveUp {
            run.timing.elapse(Self.turn)
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 || run.handler.gaveUp }
        }

        #expect(run.agent.connects == 1)
        #expect(run.agent.givenUp + run.agent.givenUpAsDead == 0)
        #expect(run.said.count == (status == nil ? 0 : 1))
        run.handler.stop()
    }

    /// Presence, and what an app says of itself, are only told: whoever asks for a phone's messages, or tells an agent
    /// its settings, waits for the answer.
    @Test func everyOtherRequestIsWaitedFor() throws {
        #expect(try #require(Self.word).isWaitedFor == false)
        #expect(!CatalogRequest.client(id: CatalogOwnID.client, CatalogClient()).isWaitedFor)

        let words = [
            CatalogRequest.pushSubscribeWord, CatalogRequest.pushUnsubscribeWord, CatalogRequest.pushTestWord, CatalogRequest.pushLogWord,
            CatalogRequest.settingsWord, CatalogRequest.subscribeWord, CatalogRequest.createWord,
        ]

        for word in words {
            #expect(CatalogRequest(ask: word, id: 1).isWaitedFor, "\(word)")
        }
    }
}
