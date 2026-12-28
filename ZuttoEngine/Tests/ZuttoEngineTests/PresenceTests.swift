//
//  PresenceTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// Leaving the app and coming back, through the store, as the app's one store is told
/// of it: away begins at the background, only a change from away to there is a
/// return, the system's time is asked for and given back, and what waits for the
/// person is not asked again by a return, but for a refused login, once a minute at
/// most, and a key that did not sign.
@MainActor
struct PresenceTests {
    private let bench = Bench()

    /// A store with the app in front and one machine, whose login the test answers.
    private func listed() async throws -> (store: ZuttoStore, machine: Machine) {
        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        #expect(await eventually { bench.ssh.held == 1 })

        return (store, try #require(store.machine(id)))
    }

    /// The same with the machine connected.
    private func connected() async throws -> (store: ZuttoStore, machine: Machine, link: FakeSSHLink) {
        let (store, machine) = try await listed()

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })

        return (store, machine, try #require(bench.ssh.links.last))
    }

    /// The app is left and comes back, the time having moved on meanwhile.
    private func leaveAndReturn(_ store: ZuttoStore, after time: Duration = .zero) {
        store.enteredBackground()
        bench.timing.elapse(time)
        store.becameActive()
    }

    private func phase(of machine: Machine, in store: ZuttoStore) -> ConnectionPhase? {
        store.state.connections.records[machine.id]?.phase
    }

    // MARK: There and away

    /// Active after inactive alone. Control Centre, the app switcher or a
    /// question of the system's make the app inactive and active again, and nothing
    /// was left: nothing connects, nothing is proven, and no time is asked for.
    @Test func activeAfterInactiveAloneIsNoReturn() async throws {
        let (store, machine, link) = try await connected()

        for _ in 0..<3 {
            store.becameActive()
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(machine.standing == .connected)
        #expect(bench.ssh.asked.count == 1)
        #expect(link.proofs.isEmpty)
        #expect(!link.isClosed)
        #expect(bench.background.begun == 0)
        #expect(store.state.presence == .there)
    }

    /// A return twice connects once.
    @Test func aReturnTwiceConnectsOnce() async throws {
        let (store, machine, link) = try await connected()

        store.enteredBackground()

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { link.isClosed })

        store.becameActive()
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })

        store.becameActive()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)
        #expect(bench.ssh.links.count == 2)
        #expect(bench.ssh.open == 1)
    }

    /// A return without leaving. A machine that refused this phone's key
    /// is asked again by a return, and an app that only became active again, however
    /// much later, did not return.
    @Test func activeAgainWithoutHavingLeftAsksNoMachineThatWaitsForThePerson() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        bench.timing.elapse(.seconds(600))
        store.becameActive()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        leaveAndReturn(store)

        #expect(await eventually { bench.ssh.asked.count == 2 })
    }

    /// Away begins at the background: the system is asked for time, every link is
    /// closed, the time is given back, and whoever asks is told that the app is away.
    @Test func leavingAsksForTimeClosesTheLinksAndGivesTheTimeBack() async throws {
        let (store, machine, link) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        store.enteredBackground()

        #expect(store.state.presence == .away)
        #expect(bench.background.begun == 1)
        #expect(bench.background.isHeld)
        #expect(await eventually { link.isClosed })
        #expect(await eventually { bench.background.ended == 1 })
        #expect(machine.standing == .connecting(.reaching))
        #expect(phase(of: machine, in: store) == .idle)
        #expect(await asker.whenOpen() == .hostNotReached(reason: "away"))

        // Told twice, it left once.
        store.enteredBackground()

        #expect(bench.background.begun == 1)

        // And however long it is away, nothing is asked of the machine.
        bench.timing.elapse(.seconds(3600))
        bench.network.change()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.timing.waiting == 0)
    }

    /// An app that goes to the background before it ever was in front left nothing.
    @Test func anAppThatWasNeverInFrontLeavesNothing() async throws {
        let store = bench.madeStore()

        store.enteredBackground()

        #expect(store.state.presence == .notYet)
        #expect(bench.background.begun == 0)
    }

    /// The time is held until what was sent has left, two seconds at most.
    @Test func theSystemsTimeIsHeldUntilTheLinksAreClosed() async throws {
        let (store, machine, link) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        #expect(await asker.whenOpen() == nil)

        let program = try await asker.run(line: "attach")

        try #require(link.programs.last).holdWhatIsSent()
        program.transport.send(Array("close\n".utf8))
        program.transport.close()

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })
        #expect(bench.background.isHeld)
        #expect(!link.isClosed)

        bench.timing.elapse(.seconds(2))

        #expect(await eventually { link.isClosed })
        #expect(await eventually { !bench.background.isHeld })
        #expect(bench.background.begun == 1 && bench.background.ended == 1)
    }

    /// If the system says earlier that the time ends: at once.
    @Test func whenTheSystemSaysThatTheTimeEndsTheLinksAreClosedAtOnce() async throws {
        let (store, machine, link) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        #expect(await asker.whenOpen() == nil)

        let program = try await asker.run(line: "attach")

        try #require(link.programs.last).holdWhatIsSent()
        program.transport.send([1])

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })
        #expect(!link.isClosed)

        bench.background.runOut()

        #expect(link.isClosed)
        #expect(!bench.background.isHeld)
        #expect(bench.background.ended == 1)

        // What the links' closing still says afterwards gives nothing back twice.
        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.background.begun == 1 && bench.background.ended == 1)
    }

    /// A return while the links of the leaving are still closing: the new link is
    /// made beside them, and the time goes back when they are closed.
    @Test func aReturnWithinASecondKeepsTheTimeUntilTheOldLinkIsClosed() async throws {
        let (store, machine, old) = try await connected()
        let asker = try #require(store.connections.asker(for: machine.id))

        #expect(await asker.whenOpen() == nil)

        let program = try await asker.run(line: "attach")

        try #require(old.programs.last).holdWhatIsSent()
        program.transport.send([1])

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })

        bench.timing.elapse(.milliseconds(500))
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(!old.isClosed)
        #expect(bench.background.isHeld)

        bench.timing.elapse(.milliseconds(1500))

        #expect(await eventually { old.isClosed })
        #expect(await eventually { !bench.background.isHeld })
        #expect(machine.standing == .connected)
        #expect(bench.ssh.open == 1)
    }

    // MARK: A try that is under way

    /// How a try and a return meet. A try that is under way when the app is left goes
    /// on for the time the leaving has; when the app comes back within it, that try
    /// is the return's try. However often the app is left and opened meanwhile, the
    /// machine is asked for one login.
    @Test func aReturnDuringATryAsksForNoSecondLogin() async throws {
        let (store, machine) = try await listed()

        for _ in 0..<5 {
            store.enteredBackground()

            #expect(machine.standing == .connecting(.reaching))
            #expect(bench.background.isHeld)

            bench.timing.elapse(.milliseconds(300))
            store.becameActive()

            // The leaving has nothing left to wait for.
            #expect(!bench.background.isHeld)
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.ssh.held == 1)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.links.count == 1 && bench.ssh.open == 1)
    }

    /// The machine takes the login after the app was left: the link is closed again,
    /// the system's time is held until it ended, and the return asks anew.
    @Test func aLoginTakenAfterTheAppWasLeftIsClosedBeforeTheTimeIsGivenBack() async throws {
        let (store, machine) = try await listed()

        bench.ssh.holdTheEndOfLinks()
        store.enteredBackground()
        bench.ssh.answer(.loggedIn)

        #expect(await eventually { bench.ssh.links.first?.isClosed == true })

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.background.isHeld)
        #expect(phase(of: machine, in: store) == .idle)
        #expect(machine.standing == .connecting(.reaching))

        bench.ssh.links.first?.end()

        #expect(await eventually { !bench.background.isHeld })
        #expect(bench.background.begun == 1 && bench.background.ended == 1)

        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 2)
    }

    /// The machine refuses the login after the app was left: that is known at the
    /// return, which does not ask again within the minute.
    @Test func aLoginRefusedAfterTheAppWasLeftIsKnownAtTheReturn() async throws {
        let (store, machine) = try await listed()

        store.enteredBackground()
        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { !bench.background.isHeld })
        #expect(machine.standing == .troubled(Trouble(.loginRefused)))

        bench.timing.elapse(.seconds(5))
        store.becameActive()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        leaveAndReturn(store, after: .seconds(60))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 2)
    }

    /// Leaves the app while a try is under way, for longer than the two seconds its
    /// leaving has, so that the try is cut, and comes back.
    ///
    /// - Parameter cuts: How many tries were cut so far, this one included.
    private func leaveUntilTheTryIsCut(_ store: ZuttoStore, cuts: Int) async {
        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.count { $0 == .seconds(2) } == cuts })

        bench.timing.elapse(.seconds(3))

        #expect(await eventually { bench.ssh.held == 0 && !bench.background.isHeld })

        store.becameActive()
    }

    /// The machine does not answer in the two seconds the leaving has: the try is cut
    /// then, and the time given back. That is no trouble: on a slow network somebody
    /// looked away for a moment, and mostly the machine was not even offered a key.
    /// The machine is as one that was not asked yet, and the return asks it at once.
    @Test func oneCutAndTheReturnAsksOnce() async throws {
        let (store, machine) = try await listed()

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })

        bench.timing.elapse(.milliseconds(1900))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.background.isHeld)
        #expect(phase(of: machine, in: store) == .trying)

        bench.timing.elapse(.milliseconds(100))

        #expect(await eventually { !bench.background.isHeld })
        #expect(await eventually { bench.ssh.held == 0 })
        #expect(phase(of: machine, in: store) == .idle)
        #expect(store.state.connections.records[machine.id]?.waitsFor == nil)
        #expect(machine.standing == .connecting(.reaching))

        bench.timing.elapse(.seconds(1))
        store.becameActive()

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(store.state.connections.records[machine.id] == ConnectionRecord(number: 1, phase: .open))
    }

    /// This phone's key may have been offered in each try that was cut, and a machine
    /// bans whoever asks too often: the third cut within a minute holds the machine
    /// back, shown as one that did not answer, and nothing asks it until the minute
    /// is over, whoever asks for its connection.
    @Test func theThirdCutWithinAMinuteHoldsTheMachineBackUntilTheMinuteIsOver() async throws {
        let (store, machine) = try await listed()

        for cuts in 1...3 {
            #expect(machine.standing == .connecting(.reaching))
            #expect(bench.ssh.asked.count == cuts)

            await leaveUntilTheTryIsCut(store, cuts: cuts)

            if cuts < 3 {
                #expect(await eventually { bench.ssh.held == 1 })
            }
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(machine.standing == .troubled(Trouble(.noAnswer, isTriedAgain: true)))
        #expect(phase(of: machine, in: store) == .heldBack)
        #expect(store.state.connections.records[machine.id]?.waitsFor == nil)
        #expect(bench.ssh.asked.count == 3)

        // Whoever asks is told so at once, and no network is touched.
        #expect(await store.connections.asker(for: machine.id)?.whenOpen() == .hostNotReached(reason: "heldBack"))

        for _ in 0..<5 {
            leaveAndReturn(store, after: .seconds(10))
        }

        bench.network.change()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 3)
        #expect(machine.standing == .troubled(Trouble(.noAnswer, isTriedAgain: true)))

        // The minute since the third cut is over at the next return.
        leaveAndReturn(store, after: .seconds(10))

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 4)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(store.state.connections.records[machine.id] == ConnectionRecord(number: 1, phase: .open))
    }

    /// The person's try lets a machine that is held back go at once.
    @Test func thePersonsTryLetsAMachineThatIsHeldBackGo() async throws {
        let (store, machine) = try await listed()

        for cuts in 1...3 {
            await leaveUntilTheTryIsCut(store, cuts: cuts)

            if cuts < 3 {
                #expect(await eventually { bench.ssh.held == 1 })
            }
        }

        #expect(machine.standing == .troubled(Trouble(.noAnswer, isTriedAgain: true)))

        store.tryAgain(machine.id)

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 4)

        // And the cuts count anew: the next one is a first.
        await leaveUntilTheTryIsCut(store, cuts: 4)

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 5)
    }

    /// Cuts that lie further apart never hold a machine back: each return asks at
    /// once.
    @Test func cutsFurtherApartNeverHoldBack() async throws {
        let (store, machine) = try await listed()

        for cuts in 1...5 {
            #expect(bench.ssh.asked.count == cuts)

            await leaveUntilTheTryIsCut(store, cuts: cuts)

            #expect(machine.standing == .connecting(.reaching))
            #expect(await eventually { bench.ssh.held == 1 })

            // Half a minute passes before the app is left again.
            bench.timing.elapse(.seconds(28))
        }

        #expect(bench.ssh.asked.count == 6)
        #expect(store.state.connections.records[machine.id]?.waitsFor == nil)
        #expect(store.state.connections.records[machine.id]?.cuts.count == 2)
    }

    /// A machine that refused this phone's key within the minute is held back by the
    /// first cut: the person's own try, left before the machine answered, is not
    /// asked again by the return a few seconds later.
    @Test func thePersonsTryThatWasLeftIsNotAskedAgainByTheReturn() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        bench.timing.elapse(.seconds(5))
        store.tryAgain(machine.id)

        #expect(await eventually { bench.ssh.held == 1 })

        store.enteredBackground()

        #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })

        bench.timing.elapse(.seconds(2))

        #expect(await eventually { bench.ssh.held == 0 })

        bench.timing.elapse(.seconds(1))
        store.becameActive()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)
        #expect(machine.standing == .troubled(Trouble(.noAnswer, isTriedAgain: true)))

        // The person's next try is a try at once.
        store.tryAgain(machine.id)

        #expect(await eventually { bench.ssh.asked.count == 3 })
    }

    // MARK: What a return asks again

    /// A refused login is asked again on a return, once a minute at most: a machine
    /// bans whoever keeps offering a key it refuses.
    @Test func aRefusedLoginIsAskedAgainOnAReturnOnceAMinuteAtMost() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        // Left and opened ten times within the minute: the machine is not asked.
        for _ in 0..<10 {
            leaveAndReturn(store, after: .seconds(5))

            #expect(machine.standing == .troubled(Trouble(.loginRefused)))
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        // The minute is over at the next return: it is asked once.
        leaveAndReturn(store, after: .seconds(10))

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })
        #expect(bench.ssh.asked.count == 2)

        // And again not within the minute after that, also while a try the return began is still under way.
        for _ in 0..<5 {
            leaveAndReturn(store, after: .seconds(10))
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)

        leaveAndReturn(store, after: .seconds(10))

        #expect(await eventually { bench.ssh.held == 1 })

        // The try the return began goes on through the next leavings and returns.
        leaveAndReturn(store, after: .seconds(1))
        leaveAndReturn(store, after: .seconds(1))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 3)
        #expect(bench.ssh.held == 1)

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        // The person's own try is a try whenever they ask.
        store.tryAgain(machine.id)

        #expect(await eventually { bench.ssh.asked.count == 4 })
    }

    /// The return asked the machine again, and that try ended otherwise than with a
    /// refusal: nothing asks once more within the minute, neither a change of the
    /// network nor the next return, whatever the machine's connection says now.
    @Test func aReturnsTryThatFailedOtherwiseIsNotFollowedByAnotherWithinTheMinute() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        leaveAndReturn(store, after: .seconds(61))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.tooSlow))

        // It is tried again by itself, and not before the minute is over.
        let standing = Standing.troubled(Trouble(.noAnswer, at: .login, isTriedAgain: true))

        #expect(await eventually { machine.standing == standing })

        bench.network.change()
        leaveAndReturn(store, after: .seconds(10))
        bench.network.change()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)
        #expect(machine.standing == standing)

        leaveAndReturn(store, after: .seconds(50))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 3)
    }

    /// A login that failed because the phone was locked, so that its key did not
    /// sign, is tried at each return: unlocking the phone is what mends it.
    @Test func aLoginThePhonesKeyDidNotSignForIsTriedOnReturn() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.keyCannotSign))

        #expect(await eventually { machine.standing == .troubled(Trouble(.phoneKeyUnusable)) })

        // Nothing asks while the app stays in front, whoever asks for the connection.
        #expect(await store.connections.asker(for: machine.id)?.whenOpen() == .needsThePerson(reason: "phoneKeyUnusable"))
        #expect(bench.ssh.asked.count == 1)

        leaveAndReturn(store)

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.keyCannotSign))

        #expect(await eventually { machine.standing == .troubled(Trouble(.phoneKeyUnusable)) })

        // At the next return too, however soon.
        leaveAndReturn(store, after: .seconds(1))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.count == 3)
    }

    /// Another machine answered at the address, as in another Wi-Fi. Each return and each change
    /// of the network asks whether the right one is back, with the trusted key alone, and what is
    /// said of the other one stays until the right one answers.
    @Test func theRightMachineIsTakenAgainAfterAnotherOneAnsweredAtItsAddress() async throws {
        let (store, machine) = try await listed()
        let shown = SSHHostKey.fresh()
        let other = SSHTrouble.otherHostKey(shown: shown, kept: .golden)
        let standing = Standing.troubled(try #require(Trouble(of: other)))
        let asked = bench.ssh.asked.last

        bench.ssh.answer(.trouble(other))
        #expect(await eventually { machine.standing == standing })

        // By time alone nothing asks.
        bench.timing.elapse(.seconds(3600))
        try await Task.sleep(for: .milliseconds(20))
        #expect(bench.ssh.asked.count == 1)

        for again in 2...5 {
            if again.isMultiple(of: 2) {
                bench.network.change()
            } else {
                leaveAndReturn(store, after: .seconds(1))
            }

            #expect(await eventually { bench.ssh.held == 1 }, "try \(again)")
            #expect(bench.ssh.asked.count == again)
            #expect(bench.ssh.asked.last == asked)
            #expect(machine.standing == standing)
            #expect(machine.changedHostKey == HostKey(line: shown.line))

            guard again < 5 else {
                break
            }

            bench.ssh.answer(.trouble(other))
            #expect(await eventually { bench.ssh.held == 0 && store.state.connections.records[machine.id]?.phase == .failed(other) })
            #expect(machine.standing == standing)
        }

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(machine.changedHostKey == nil)
    }

    /// What leaving the app cannot have mended is never asked again by a return, by
    /// a change of the network or by time: a host key that nobody trusted yet, and a server this
    /// app cannot speak with.
    @Test(arguments: [
        SSHTrouble.unknownHostKey(.golden),
        .notSSH,
        .nothingInCommon,
    ])
    func whatOnlyThePersonCanMendIsNotAskedAgainByAReturn(trouble: SSHTrouble) async throws {
        let (store, machine) = try await listed()
        let standing = Standing.troubled(try #require(Trouble(of: trouble)))

        bench.ssh.answer(.trouble(trouble))

        #expect(await eventually { machine.standing == standing })

        leaveAndReturn(store, after: .seconds(600))
        bench.network.change()
        bench.timing.elapse(.seconds(3600))
        leaveAndReturn(store)

        try await Task.sleep(for: .milliseconds(20))

        #expect(machine.standing == standing)
        #expect(bench.ssh.asked.count == 1)

        // Only the person lets it go.
        store.tryAgain(machine.id)

        #expect(await eventually { bench.ssh.asked.count == 2 })
    }

    /// What may pass by itself is tried again by whoever follows the machine's agent:
    /// after waits that grow from half a second, at once when the network changes,
    /// the waits beginning anew, and at a return. The machine shows what was wrong
    /// through each try.
    @Test(arguments: [SSHTrouble.offline, .localNetworkDenied, .unknownName, .noAnswer, .refused, .tooSlow, .ended(.machineClosed)])
    func whatMayPassIsTriedAgainAfterWaitsThatGrowAndAtOnceWhenTheNetworkChanges(trouble: SSHTrouble) async throws {
        let (store, machine) = try await listed()
        let standing = Standing.troubled(try #require(Trouble(of: trouble, isTriedAgain: true)))

        bench.ssh.answer(.trouble(trouble))

        #expect(await eventually { machine.standing == standing })

        for (tries, wait) in [Duration.milliseconds(500), .seconds(1), .seconds(2)].enumerated() {
            #expect(await eventually { bench.timing.waits.last == wait && bench.timing.waiting == 1 }, "the wait before try \(tries + 2)")

            bench.timing.elapse(wait - .milliseconds(1))

            try await Task.sleep(for: .milliseconds(20))

            #expect(bench.ssh.asked.count == tries + 1)

            bench.timing.elapse(.milliseconds(1))

            #expect(await eventually { bench.ssh.held == 1 })
            #expect(bench.ssh.asked.count == tries + 2)
            #expect(machine.standing == standing)

            bench.ssh.answer(.trouble(trouble))
        }

        #expect(await eventually { bench.timing.waits.last == .seconds(4) && bench.timing.waiting == 1 })

        // A change of the network tries at once, and the waits begin anew.
        bench.network.change()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(machine.standing == standing)

        bench.ssh.answer(.trouble(trouble))

        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) && bench.timing.waiting == 1 })

        // And so does a return, with nothing left waiting from before.
        leaveAndReturn(store)

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(machine.standing == .connecting(.reaching))
        #expect(bench.ssh.asked.count == 6)
        #expect(bench.timing.waiting == 0)
    }

    // MARK: A change of the network

    /// A change of the network in front: the link there is has to answer, and one
    /// that does not is ended.
    @Test func aChangeOfTheNetworkHasTheLinkProven() async throws {
        let (store, machine, link) = try await connected()

        bench.network.change()

        #expect(phase(of: machine, in: store) == .doubted)
        #expect(machine.standing == .connected)
        #expect(await eventually { link.proofs == [.seconds(3)] })

        link.prove(true)

        #expect(await eventually { phase(of: machine, in: store) == .open })
        #expect(bench.ssh.asked.count == 1)

        // On the next network the machine does not answer.
        bench.network.change()
        link.prove(false)

        #expect(await eventually { machine.standing == .troubled(Trouble(.noAnswer, isTriedAgain: true)) })
        #expect(phase(of: machine, in: store) == .unproven)
        #expect(link.isClosed)

        // It is tried again after a wait, which does not pass here, and at once at the next change of
        // the network.
        #expect(await eventually { bench.timing.waits.contains(.milliseconds(500)) })
        #expect(bench.ssh.asked.count == 1)

        bench.network.change()

        #expect(await eventually { bench.ssh.held == 1 })
    }
}
