//
//  AskingOverAnHourTests.swift
//  ZuttoEngineTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// How often a machine's SSH server is asked for a login over an hour of the played
/// clock, through the store: by a machine that refuses this phone's key, one that is
/// held back, one whose try was cut, and one that does not answer. Whoever follows a
/// machine's agent tries again by itself now, and none of it may ask a server that
/// refuses more often than once a minute, or spin.
///
/// The clock moves from one thing that waits to the next, never by guessing: each
/// step says what it waits for.
@MainActor
@Suite(.timeLimit(.minutes(3)))
struct AskingOverAnHourTests {
    /// What the played machine answers every login with, until the test says
    /// otherwise.
    private nonisolated final class Answering: Sendable {
        let answer = Mutex<FakeSSHConnector.Answer?>(nil)
    }

    private let answering = Answering()
    private let bench: Bench

    private static let hour = Duration.seconds(3600)

    init() {
        bench = Bench(ssh: FakeSSHConnector { [answering] _ in answering.answer.withLock { $0 } })
    }

    private func answer(_ answer: FakeSSHConnector.Answer?) {
        answering.answer.withLock { $0 = answer }
    }

    /// A store with the app in front and one machine, whose logins are answered as
    /// the test said.
    private func listed() async throws -> (store: ZuttoStore, id: Machine.ID) {
        let store = await bench.store()

        return (store, try #require(store.addAndSave(.sample())))
    }

    private func record(of id: Machine.ID, in store: ZuttoStore) -> ConnectionRecord? {
        store.state.connections.records[id]
    }

    private func followed(_ id: Machine.ID, in store: ZuttoStore) -> MachineCatalog? {
        store.state.catalog?.machines[id.catalog]
    }

    /// How many logins the machine was asked for.
    private var asked: Int {
        bench.ssh.asked.count
    }

    /// Lets what is under way settle, where nothing is expected to happen.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(20))
    }

    // MARK: A machine that refuses

    /// A machine that refuses this phone's key, and the person stays in the app for
    /// an hour, the network changing every five minutes: it was asked once, and
    /// nothing waits to ask it.
    @Test func aMachineThatRefusesIsAskedOnceWhileTheAppStaysInFront() async throws {
        answer(.trouble(.loginRefused))

        let (store, id) = try await listed()

        #expect(await eventually { followed(id, in: store)?.phase == .unreachable(.needsThePerson("loginRefused")) })
        #expect(asked == 1)

        for _ in 0..<12 {
            bench.timing.elapse(.seconds(300))
            bench.network.change()

            try await settle()

            #expect(asked == 1)
            #expect(bench.timing.waiting == 0)
        }

        #expect(followed(id, in: store)?.retries == 0)
        #expect(bench.timing.waits == [.seconds(60)])
    }

    /// The same machine, and the app is left and returned to every twenty seconds
    /// for an hour: each return may have mended it, and asks, once a minute at most.
    @Test func aMachineThatRefusesIsAskedOnceAMinuteAtMostHoweverOftenTheAppReturns() async throws {
        answer(.trouble(.loginRefused))

        let (store, id) = try await listed()

        #expect(await eventually { followed(id, in: store)?.phase == .unreachable(.needsThePerson("loginRefused")) })

        var moments = [Duration.zero]
        var passed = Duration.zero

        while passed < Self.hour {
            store.enteredBackground()
            bench.timing.elapse(.seconds(20))
            passed += .seconds(20)

            let isHeldBack = record(of: id, in: store)?.isHeldBack(at: bench.timing.now) == true
            let before = asked

            store.becameActive()

            if isHeldBack {
                try await Task.sleep(for: .milliseconds(3))

                #expect(asked == before, "asked within the minute, \(passed) in")
            } else {
                #expect(await eventually { asked == before + 1 && followed(id, in: store)?.phase == .unreachable(.needsThePerson("loginRefused")) }, "\(passed) in")

                moments.append(passed)
            }
        }

        // Once at the start, and once in each of the sixty minutes.
        #expect(asked == 61)
        #expect(zip(moments, moments.dropFirst()).allSatisfy { $1 - $0 >= .seconds(60) })
    }

    /// A machine that refused once and does not finish a login from then on, for an
    /// hour in front: each such login holds it back anew for a minute. Whoever
    /// follows its agent tries again after its own waits, which grow to a quarter
    /// of a minute on the phone: every one of them comes due within the hold, is
    /// told to stand by, and is made when the hold ends. Never more than one login
    /// a minute, however short the waits are, and nothing asks between.
    @Test func aMachineThatRefusedAndIsSlowFromThenOnIsAskedOnceAMinuteAtMost() async throws {
        answer(.trouble(.loginRefused))

        let (store, id) = try await listed()

        #expect(await eventually { followed(id, in: store)?.phase == .unreachable(.needsThePerson("loginRefused")) })

        // The app is left for a minute, and the machine is slow from the return on.
        answer(.trouble(.tooSlow))
        store.enteredBackground()
        bench.timing.elapse(.seconds(60))
        store.becameActive()

        let hold = Duration.seconds(60)
        var moments = [Duration.seconds(60)]
        var stoodBy = 0

        while true {
            let logins = moments.count + 1
            let passed = moments[moments.count - 1]

            // The login was not finished: the machine is held back for a minute. The agent's follower
            // waits to try again; or, where it asked only after the return's own try had ended, it was
            // told to stand by at once.
            #expect(await eventually { asked == logins && record(of: id, in: store)?.phase == .failed(.tooSlow) }, "\(passed) in")
            #expect(record(of: id, in: store)?.heldBackUntil == bench.timing.now + hold)
            #expect(await eventually { bench.timing.waiting == 2 || record(of: id, in: store)?.owesATry == true }, "\(passed) in")

            let isOwed = record(of: id, in: store)?.owesATry == true
            let wait = isOwed ? .zero : try #require(bench.timing.waits.last)

            guard passed + max(wait, hold) <= Self.hour else {
                break
            }

            if wait < hold {
                // Its wait is over within the hold: its try is told to stand by, and made when the hold ends.
                bench.timing.elapse(wait)

                #expect(await eventually { record(of: id, in: store)?.owesATry == true }, "\(passed) in")
                #expect(asked == logins)

                // Nothing waits but the hold's own end.
                #expect(await eventually { bench.timing.waiting == 1 })

                stoodBy += 1
                bench.timing.elapse(hold - wait)
            } else {
                // The hold ends first, and asks nothing: the agent's follower waits for its own try.
                bench.timing.elapse(hold)

                try await settle()

                #expect(asked == logins)
                #expect(record(of: id, in: store)?.owesATry == false)

                bench.timing.elapse(wait - hold)
            }

            moments.append(passed + max(wait, hold))
        }

        // Every wait was shorter than the hold, so every try stood by and was made when the hold
        // ended: a minute apart, each of them, for the whole hour.
        #expect(bench.timing.waits.filter { $0 != hold && $0 != .seconds(2) }.max() == CatalogState.phonesLongestWait)
        #expect(stoodBy == moments.count - 1)
        #expect(moments.prefix(8).map { $0 / .seconds(1) } == [60, 120, 180, 240, 300, 360, 420, 480])
        #expect(zip(moments, moments.dropFirst()).allSatisfy { $1 - $0 >= hold })
        #expect(Set(zip(moments, moments.dropFirst()).map { ($1 - $0) / .seconds(1) }) == [60])
        #expect(asked == 1 + moments.count)
        #expect(asked == 61)
        #expect(store.disagreements.isEmpty)
    }

    // MARK: A machine that is held back, and one whose try was cut

    /// A machine whose tries the app's leaving cut three times within a minute is
    /// held back; and then the person stays in the app for an hour, while the
    /// machine does not answer. Nothing asks it within the minute; then it is asked,
    /// once, and from there on after the waits that grow, as any machine that is not
    /// reached.
    @Test func aMachineHeldBackForItsCutsIsAskedWhenTheMinuteIsOverAndThenAfterWaitsThatGrow() async throws {
        let (store, id) = try await listed()

        for cut in 1...3 {
            #expect(await eventually { bench.ssh.held == 1 }, "cut \(cut)")

            store.enteredBackground()

            #expect(await eventually { bench.timing.waits.count { $0 == .seconds(2) } == cut })

            bench.timing.elapse(.seconds(2))

            #expect(await eventually { bench.ssh.held == 0 && !bench.background.isHeld })

            // One cut is no trouble: the return asks again at once.
            store.becameActive()
        }

        try await settle()

        #expect(asked == 3)
        #expect(record(of: id, in: store)?.phase == .heldBack)
        #expect(await eventually { bench.timing.waiting == 1 })

        // Within the minute, in front: nothing, however the network changes.
        answer(.trouble(.noAnswer))

        for _ in 0..<59 {
            bench.timing.elapse(.seconds(1))
            bench.network.change()
        }

        try await settle()

        #expect(asked == 3)

        // The minute is over: once, and then as any machine that is not reached.
        bench.timing.elapse(.seconds(1))

        #expect(await eventually { asked == 4 })

        let tries = try await triesWhileNotReached(for: Self.hour, in: store, of: id)

        #expect(asked == 4 + tries)
        #expect(tries == Self.triesInAnHour)
    }

    /// One try that the app's leaving cut is no trouble: the return asks at once,
    /// and nothing is held back or waits longer for it.
    @Test func aTryThatWasCutIsAskedAgainAtOnceAtTheReturn() async throws {
        let (store, id) = try await listed()

        #expect(await eventually { bench.ssh.held == 1 })

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })

        bench.timing.elapse(.seconds(2))

        #expect(await eventually { bench.ssh.held == 0 && !bench.background.isHeld })
        #expect(record(of: id, in: store)?.heldBackUntil == nil)
        #expect(followed(id, in: store)?.retries == 0)

        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(asked == 2)
        #expect(bench.timing.waiting == 0)
    }

    // MARK: A machine that does not answer

    /// A machine that does not answer, for an hour in front: it is tried again after
    /// waits that double from half a second to the phone's quarter of a minute, and
    /// by nothing else.
    @Test func aMachineThatDoesNotAnswerIsTriedAfterWaitsThatGrowToAQuarterOfAMinute() async throws {
        answer(.trouble(.noAnswer))

        let (store, id) = try await listed()

        #expect(await eventually { asked == 1 })

        let tries = try await triesWhileNotReached(for: Self.hour, in: store, of: id)

        #expect(tries == Self.triesInAnHour)
        #expect(asked == 1 + tries)
        #expect(bench.timing.waits.max() == .seconds(15))
        #expect(bench.timing.waits.prefix(7) == [.milliseconds(500), .seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(15), .seconds(15)])
    }

    /// How many tries the waits that grow from half a second to a quarter of a
    /// minute make in an hour: five within the first 15.5 s, and one every quarter
    /// of a minute after. Each is a connection that is tried, and no login, as
    /// nothing answers.
    private static let triesInAnHour = 243

    /// Lets the time pass from one wait of the agent's follower to the next, while
    /// the machine is not reached, and counts the tries that were made in it.
    private func triesWhileNotReached(for time: Duration, in store: ZuttoStore, of id: Machine.ID) async throws -> Int {
        var passed = Duration.zero
        var tries = 0

        while true {
            let before = asked

            #expect(await eventually { bench.timing.waiting == 1 && followed(id, in: store)?.phase == .reconnecting(.notReached("noAnswer")) })

            let wait = try #require(bench.timing.waits.last)

            guard passed + wait <= time else {
                return tries
            }

            bench.timing.elapse(wait)
            passed += wait
            tries += 1

            #expect(await eventually { asked == before + 1 }, "\(passed) in")
        }
    }
}
