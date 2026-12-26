//
//  StoreHoldTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// A machine that is held back, through the store: from what holds it back, a login
/// it did not take, tries the app's leaving cut and both with a key that did not
/// sign, to the moment it is asked again. In each order the state and the connection
/// say the same after every action, which the bench sees to.
///
/// A hold that does not hold has a try made that the played machine never answers,
/// and whoever asked would wait for it for good: so each test has a limit.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StoreHoldTests {
    private let bench = Bench()

    private static let heldBack = SessionLaunchError.hostNotReached(reason: "heldBack")

    /// A store with the app in front and one machine, whose first try is under way.
    private func trying() async throws -> (store: ZuttoStore, id: Machine.ID) {
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        #expect(await eventually { bench.ssh.held == 1 })

        return (store, id)
    }

    /// Leaves the app during the try that is under way, and lets the time the leaving
    /// has pass: the try is cut.
    private func leaveAndCut(_ store: ZuttoStore) async {
        let waits = bench.timing.waits.count

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.dropFirst(waits).contains(.seconds(2)) })

        bench.timing.elapse(.seconds(2))

        #expect(await eventually { bench.ssh.held == 0 && !bench.background.isHeld })
    }

    /// Lets what is under way go on, and says how many tries were made by then.
    private func asked() async throws -> Int {
        try await Task.sleep(for: .milliseconds(30))

        return bench.ssh.asked.count
    }

    private func phase(of id: Machine.ID, in store: ZuttoStore) -> ConnectionPhase? {
        store.state.connections.records[id]?.phase
    }

    // MARK: Cuts

    /// A machine that is only slow, left three times during its try, and then the
    /// person stays in the app: it is held back, shown as one that did not answer,
    /// and nothing reaches it, whoever asks. When the minute after the third cut is
    /// over it is asked, once and by itself, as no return and no change of the
    /// network would come.
    @Test func aMachineHeldBackForItsCutsIsAskedWhenTheMinuteIsOverInFront() async throws {
        let (store, id) = try await trying()
        let machine = try #require(store.machine(id))

        for cut in 1...3 {
            #expect(await eventually { bench.ssh.held == 1 }, "cut \(cut)")
            await leaveAndCut(store)
            bench.timing.elapse(.seconds(1))
            store.becameActive()
        }

        #expect(try await asked() == 3)
        #expect(phase(of: id, in: store) == .heldBack)
        #expect(machine.standing == .troubled(Trouble(.noAnswer, at: .reaching, isTriedAgain: true)))

        // Whoever asks is told at once, and a change of the network asks nothing.
        let asker = try #require(store.connections.asker(for: id))

        #expect(await asker.whenOpen() == Self.heldBack)

        bench.network.change()
        bench.timing.elapse(.seconds(58))

        #expect(try await asked() == 3)
        #expect(await asker.whenOpen() == Self.heldBack)

        // A minute after the third cut.
        bench.timing.elapse(.seconds(1))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 4)
        #expect(machine.standing == .connecting(.reaching))

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(store.state.connections.records[id]?.cuts == [])

        // Once: nothing follows by itself.
        bench.timing.elapse(.seconds(3600))

        #expect(try await asked() == 4)
    }

    /// The person's own try ends the hold and the wait for its end: it is a try at
    /// any time. A machine that still does not answer then is tried again as any
    /// that was not reached, after the wait of whoever follows its agent, and by
    /// nothing else when the minute would have been over.
    @Test func thePersonsTryEndsTheHoldForCuts() async throws {
        let (store, id) = try await trying()

        for _ in 1...3 {
            #expect(await eventually { bench.ssh.held == 1 })
            await leaveAndCut(store)
            store.becameActive()
        }

        #expect(try await asked() == 3)

        store.tryAgain(id)

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(store.state.connections.records[id]?.heldBackUntil == nil)

        bench.ssh.answer(.trouble(.noAnswer))

        #expect(await eventually { phase(of: id, in: store) == .failed(.noAnswer) })
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) })
        #expect(try await asked() == 4)

        // The one wait there is.
        #expect(bench.timing.waiting == 1)

        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 5)
    }

    /// A key that did not sign is asked again at each return, and each of those tries
    /// may offer it: three that the leaving cut hold the machine back too, until the
    /// minute is over and the app is returned to.
    @Test func aKeyThatDidNotSignIsNotOfferedAtEveryReturn() async throws {
        let (store, id) = try await trying()

        bench.ssh.answer(.trouble(.keyCannotSign))

        #expect(await eventually { phase(of: id, in: store) == .failed(.keyCannotSign) })

        store.enteredBackground()
        store.becameActive()

        for cut in 1...3 {
            #expect(await eventually { bench.ssh.held == 1 }, "cut \(cut)")
            await leaveAndCut(store)
            bench.timing.elapse(.seconds(1))
            store.becameActive()
        }

        for _ in 1...5 {
            store.enteredBackground()
            bench.timing.elapse(.seconds(3))
            store.becameActive()
        }

        #expect(try await asked() == 4)
        #expect(phase(of: id, in: store) == .failed(.keyCannotSign))

        let asker = try #require(store.connections.asker(for: id))

        #expect(await asker.whenOpen() == .needsThePerson(reason: "phoneKeyUnusable"))

        // The person stays: the minute ends, and the machine waits on for a return.
        bench.timing.elapse(.seconds(60))

        #expect(try await asked() == 4)

        store.enteredBackground()
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 5)
    }

    // MARK: A login that was not taken

    /// A machine that refused long ago, a return whose try finds no network, and the
    /// network two seconds later: no login was asked meanwhile, so the machine is
    /// asked at once.
    @Test func aRefusedMachineWhoseReturnFoundNoNetworkIsAskedWhenTheNetworkComes() async throws {
        let (store, id) = try await trying()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { phase(of: id, in: store) == .failed(.loginRefused) })

        store.enteredBackground()
        bench.timing.elapse(.seconds(600))
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.offline))

        #expect(await eventually { phase(of: id, in: store) == .failed(.offline) })

        // Whoever follows its agent waits to try again, and the network comes first.
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) && bench.timing.waiting == 1 })

        bench.network.change()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 3)
    }

    /// The minute holds for everyone: after a refusal, a return's try that the
    /// machine did not finish in time, neither a change of the network nor whoever
    /// asks through `MachineConnection` gets a login out of it within the minute.
    /// Whoever follows its agent tries it again by itself, and that try, which came
    /// due within the minute, is made once when the minute is over.
    @Test func whoeverAsksThroughTheConnectionGetsNoLoginWithinTheMinuteEither() async throws {
        let (store, id) = try await trying()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { phase(of: id, in: store) == .failed(.loginRefused) })

        let asker = try #require(store.connections.asker(for: id))

        #expect(await asker.whenOpen() == .needsThePerson(reason: "loginRefused"))

        store.enteredBackground()
        bench.timing.elapse(.seconds(61))
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.tooSlow))

        #expect(await eventually { phase(of: id, in: store) == .failed(.tooSlow) })

        // Whoever follows its agent waits to try again.
        #expect(await eventually { bench.timing.waits.contains(.milliseconds(500)) })

        bench.network.change()

        #expect(await asker.whenOpen() == Self.heldBack)

        bench.timing.elapse(.seconds(59))

        #expect(await asker.whenOpen() == Self.heldBack)
        #expect(await eventually { store.state.connections.records[id]?.owesATry == true })
        #expect(try await asked() == 2)

        bench.timing.elapse(.seconds(1))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(try await asked() == 3)
        #expect(store.state.connections.records[id]?.owesATry == false)

        // Whoever asks meanwhile waits for that try.
        let asking = Task { await asker.whenOpen() }

        #expect(try await asked() == 3)

        bench.ssh.answer(.loggedIn)

        #expect(await asking.value == nil)
    }

    /// The person's try within the minute of a refusal, left before the machine
    /// answered: the machine is held back, its try owed, and asked when the minute
    /// after the refusal is over, in front.
    @Test func thePersonsTryThatWasCutIsOwedUntilTheMinuteIsOver() async throws {
        let (store, id) = try await trying()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { phase(of: id, in: store) == .failed(.loginRefused) })

        bench.timing.elapse(.seconds(5))
        store.tryAgain(id)

        #expect(await eventually { bench.ssh.held == 1 })

        await leaveAndCut(store)

        #expect(phase(of: id, in: store) == .heldBack)

        bench.timing.elapse(.seconds(3))
        store.becameActive()
        bench.timing.elapse(.seconds(49))

        #expect(try await asked() == 2)

        bench.timing.elapse(.seconds(1))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 3)
    }

    // MARK: Leaving again

    /// A try the machine took after the app was left has its link closed again, and
    /// the leaving waits for that link's end. A return meanwhile does not give that
    /// wait up: when the app is left again at once, the time the system gave is held
    /// until the link ended.
    @Test func aReturnDoesNotGiveUpTheWaitForAnUnusedLinksEnd() async throws {
        let (store, id) = try await trying()

        store.enteredBackground()
        bench.ssh.holdTheEndOfLinks()
        bench.ssh.answer(.loggedIn)

        #expect(await eventually { bench.ssh.links.count == 1 && bench.ssh.links[0].isClosed })

        store.becameActive()

        // The return's own try, as the first one's link was never handed out.
        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.background.isHeld)

        store.enteredBackground()
        bench.ssh.answer(.trouble(.refused))

        #expect(await eventually { phase(of: id, in: store) == .failed(.refused) })

        // The return's try is over, and is let go of a few turns later, however busy
        // the main actor is. What is waited for still is the first one's link.
        #expect(await eventually { store.connections.leaving.count == 1 })

        try await Task.sleep(for: .milliseconds(30))

        #expect(bench.background.isHeld)
        #expect(store.connections.leaving.count == 1)

        bench.ssh.links[0].end()

        #expect(await eventually { !bench.background.isHeld })
        #expect(bench.background.begun == 1)
        #expect(bench.background.ended == 1)
        #expect(store.connections.leaving.isEmpty)
    }
}
