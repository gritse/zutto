//
//  ConnectionDoubtTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// What a doubt means on the phone's way to a machine (`MachineConnection.doubt`), on
/// a played link: it ends nothing, has the link proven at once and without anybody
/// asking, and only a proof that failed ends a link. A doubt about a link that is not
/// the one there now is dropped.
@MainActor
struct ConnectionDoubtTests {
    private let bench = ConnectionBench()

    /// Asked of `MachineConnection`: `doubt()` ends nothing.
    @Test func aDoubtEndsNothing() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let link = await bench.open(agent)

        _ = await tab.whenOpen()

        let riding = try await tab.run(line: "attach")

        agent.doubt()

        // The link is there, and so is the program that rides it.
        #expect(!link.isClosed)
        #expect(link.programs.count == 1)
        #expect(link.programs.first?.isClosed == false)
        #expect(bench.reports == [.trying, .opened, .doubted])

        link.prove(true)
        await bench.until { bench.reports.last == .proven }

        #expect(!link.isClosed)
        #expect(link.programs.first?.isClosed == false)
        #expect(bench.ssh.asked.count == 1)

        // The program still carries what is sent.
        riding.transport.send([1, 2, 3])

        #expect(link.programs.first?.sent == [1, 2, 3])
    }

    /// A doubted connection is proven before it is used again: the doubt starts the
    /// proof itself, at once, with the proof's limit, and one at a time.
    @Test func aDoubtStartsOneProofAtOnceWithItsLimit() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let link = await bench.open(agent)

        _ = await tab.whenOpen()

        agent.doubt()

        // Nobody asked for the connection, and the proof is under way all the same.
        await bench.until { link.proving == 1 }

        #expect(link.proofs == [.seconds(3)])

        // More doubts meanwhile, whoever has them, begin no second proof.
        agent.doubt()
        tab.doubt()

        try await Task.sleep(for: .milliseconds(20))

        #expect(link.proofs == [.seconds(3)])
        #expect(bench.reports == [.trying, .opened, .doubted])

        link.prove(true)
        await bench.until { bench.reports.last == .proven }

        // Proven, the mark is gone: the next doubt is proven anew.
        tab.doubt()
        await bench.until { link.proving == 1 }

        #expect(link.proofs == [.seconds(3), .seconds(3)])
    }

    /// A doubted connection is proven before it is used again: whoever asks for the
    /// connection while it is being proven waits for the proof, and is handed the link
    /// when it answered.
    @Test func whoAsksDuringAProofWaitsForItAndKeepsTheLinkThatAnswers() async throws {
        let agent = bench.asker()
        let other = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        let asked = Task { await other.whenOpen() }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        link.prove(true)

        #expect(await asked.value == nil)
        #expect(bench.ssh.asked.count == 1)
        #expect(!link.isClosed)
        #expect(bench.reports == [.trying, .opened, .doubted, .proven])
    }

    /// A doubted connection is proven before it is used again: a link that does not
    /// prove itself is given up, so that nothing more of it leaves the phone, and
    /// whoever waited has another made.
    @Test func aLinkThatDoesNotProveItselfIsEndedAndTheNextWhoAsksHasAnotherMade() async throws {
        let agent = bench.asker()
        let other = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        let asked = Task { await other.whenOpen() }

        try await Task.sleep(for: .milliseconds(20))

        link.prove(false)
        await bench.until { bench.ssh.held == 1 }

        #expect(link.isClosed)
        #expect(link.isGivenUp)
        #expect(bench.reports == [.trying, .opened, .doubted, .unproven, .trying])

        bench.ssh.answer(.loggedIn)

        #expect(await asked.value == nil)
        #expect(bench.ssh.links.count == 2)
        #expect(!bench.link.isClosed)
    }

    /// The most natural thing to do with a terminal that froze: back to the list.
    /// Its program is closed here, and the machine does not say that it is over, so
    /// what it was sent may still be on its way: the link has to prove itself at
    /// once, with the app in front and nobody asking, and is given up when it does
    /// not. Kept, or closed in order, it would deliver late.
    @Test(arguments: [true, false])
    func aProgramClosedHereWithoutTheMachinesWordPutsItsLinkInDoubt(answers: Bool) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        played.holdItsEnd()
        program.transport.send(Array("yes\n".utf8))
        program.transport.close()

        await bench.until { played.waitingForItsEnd == 1 }

        #expect(link.proofs.isEmpty)

        played.runOutOfTime()
        await bench.until { link.proving == 1 }

        #expect(bench.reports == [.trying, .opened, .doubted])
        #expect(!link.isClosed)

        link.prove(answers)
        await bench.until { bench.reports.count == 4 }

        #expect(bench.reports == [.trying, .opened, .doubted, answers ? .proven : .unproven])
        #expect(link.isClosed == !answers)
        #expect(link.isGivenUp == !answers)
    }

    /// The machine's word of a closed program's end is no doubt.
    @Test func aProgramClosedHereWithTheMachinesWordPutsNothingInDoubt() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")

        program.transport.close()
        try #require(link.programs.first).end(.exited(0))

        #expect(await program.ending(within: .seconds(2)).how == .exited(0))

        try await Task.sleep(for: .milliseconds(20))

        #expect(link.proofs.isEmpty)
        #expect(bench.reports == [.trying, .opened])
    }

    /// A doubt after which nobody asks is gone within the
    /// proof's limit, one way or the other. The link is handed the limit, 3 s, and
    /// what it answers settles the doubt at once.
    @Test(arguments: [true, false])
    func aDoubtAfterWhichNobodyAsksIsGoneWithinTheProofsLimit(answers: Bool) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        #expect(link.proofs == [ConnectionTimes().proof])
        #expect(ConnectionTimes().proof == .seconds(3))

        // The link answers, or its limit runs out, which it says as "no".
        link.prove(answers)
        await bench.until { bench.reports.count == 4 }

        #expect(bench.reports == [.trying, .opened, .doubted, answers ? .proven : .unproven])
        #expect(link.isClosed == !answers)
        #expect(link.isGivenUp == !answers)

        // Nobody asked: nothing was made in its place.
        #expect(bench.ssh.asked.count == 1)
    }

    /// A doubt that arrives after the link was replaced is
    /// dropped. It is about the link that is gone, and says nothing of the new one.
    @Test func aDoubtAboutALinkThatWasReplacedIsDropped() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let old = await bench.open(agent)

        // The machine ends the link, and the tab has another made.
        old.tell(.ended(.machineClosed))
        await bench.until { bench.reports.last == .ended(.machineClosed) }

        let new = await bench.open(tab)

        #expect(new !== old)

        // The agent's channel learns late how its program on the old link ended.
        agent.doubt()

        try await Task.sleep(for: .milliseconds(20))

        #expect(new.proofs.isEmpty)
        #expect(!new.isClosed)
        #expect(bench.reports == [.trying, .opened, .ended(.machineClosed), .trying, .opened])

        // Once it asked again it rides the new link, and its doubt is about that one.
        #expect(await agent.whenOpen() == nil)

        agent.doubt()
        await bench.until { new.proving == 1 }

        #expect(new.proofs == [.seconds(3)])
    }

    @Test func aDoubtOfOneWhoNeverAskedIsDropped() async throws {
        let link = await bench.open(bench.asker())

        bench.asker().doubt()

        try await Task.sleep(for: .milliseconds(20))

        #expect(link.proofs.isEmpty)
        #expect(bench.reports == [.trying, .opened])
    }

    /// What the network says of a link has it proven too: when it stops carrying
    /// data, and when it carries again.
    @Test(arguments: [SSHLinkEvent.notUsable, .usable])
    func aLinkWhoseNetworkChangesHasToProveItself(event: SSHLinkEvent) async throws {
        let link = await bench.open(bench.asker())

        link.tell(event)
        await bench.until { link.proving == 1 }

        #expect(bench.reports == [.trying, .opened, .doubted])
        #expect(!link.isClosed)
    }

    /// A link that is being proven is not let go meanwhile, however long nothing rode
    /// it: it would read as one that rests, though nothing says that it answers.
    @Test func aLinkIsNotLetGoWhileItIsBeingProven() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        await bench.until { bench.timing.waiting == 1 }
        agent.doubt()
        await bench.until { link.proving == 1 && bench.timing.waiting == 0 }

        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.reports == [.trying, .opened, .doubted])

        // Proven, the half minute counts anew.
        link.prove(true)
        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }

        #expect(bench.reports == [.trying, .opened, .doubted, .proven, .rested])
    }

    @Test func theStoresOwnProofIsADoubtOfTheLinkThereIs() async throws {
        let link = await bench.open(bench.asker())

        bench.connections.execute(.prove(connection: 1))
        await bench.until { link.proving == 1 }

        link.prove(false)
        await bench.until { bench.reports.last == .unproven }

        #expect(link.isClosed)

        // Without a link there is nothing to prove.
        bench.connections.execute(.prove(connection: 1))

        #expect(bench.reports == [.trying, .opened, .doubted, .unproven])
    }

    // MARK: A link that ended while it was in doubt

    /// The machine ends a link that is being proven. Its proof fails in the same
    /// moment, and is heard here before the link's own word of its end, which comes
    /// another way: the link is given up, and nothing is told of it until it said
    /// how it ended. It ended as the machine closed it, and that is what is told,
    /// not that it did not answer. Whoever asks for the connection meanwhile waits,
    /// and has another made then.
    @Test(arguments: [SSHLinkEnd.machineClosed, .broke("reset")])
    func aLinkThatEndedByItselfIsToldAsThatWhenItsFailedProofIsHeardFirst(end: SSHLinkEnd) async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        link.holdItsEvents()
        link.tell(.ended(end))

        // The failed proof was heard: the link is given up.
        await bench.until { link.isGivenUp }

        bench.ssh.willAnswer(.loggedIn)

        let asking = Task {
            await tab.whenOpen()
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports == [.trying, .opened, .doubted])
        #expect(bench.ssh.links.count == 1)

        link.tellHeld()

        #expect(await asking.value == nil)
        #expect(bench.reports == [.trying, .opened, .doubted, .ended(end), .trying, .opened])
        #expect(bench.ssh.links.count == 2)
    }

    /// The other order: the link's end is heard first, and its failed proof after
    /// it says nothing more.
    @Test func aLinkThatEndedByItselfIsToldAsThatWhenItsEndIsHeardFirst() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        link.holdItsProofs()
        link.tell(.ended(.machineClosed))
        await bench.until { bench.reports.last == .ended(.machineClosed) }

        link.prove(false)

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports == [.trying, .opened, .doubted, .ended(.machineClosed)])
        #expect(!link.isGivenUp)
    }

    /// A link that is silent and did not end is given up, ends here by that, and
    /// is told as one that did not prove itself: only once it ended.
    @Test func aLinkThatDidNotProveItselfIsToldOnceItEnded() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        link.holdItsEvents()
        link.prove(false)
        await bench.until { link.isGivenUp }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports == [.trying, .opened, .doubted])

        link.tellHeld()
        await bench.until { bench.reports.count == 4 }

        #expect(bench.reports == [.trying, .opened, .doubted, .unproven])
    }

    /// The connection is over while a link that was given up has not said its end
    /// yet, as its machine went: nothing waits for it any more.
    @Test func aGivenUpLinkWhoseConnectionIsOverIsWaitedForNoMore() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        link.holdItsEvents()
        link.prove(false)
        await bench.until { link.isGivenUp }

        let asking = Task {
            await agent.whenOpen()
        }

        try await Task.sleep(for: .milliseconds(20))

        bench.connections.execute(.end(connection: 1))

        #expect(await asking.value != nil)
        #expect(bench.reports == [.trying, .opened, .doubted])

        link.tellHeld()
    }

    // MARK: Waiting for what a proof comes to

    /// Whoever doubted a link hears what its proof came to, once it is over.
    @Test(arguments: [true, false])
    func whoeverDoubtedALinkHearsWhatItsProofCameTo(answers: Bool) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()

        let heard = Task {
            await agent.whenProven()
        }

        await bench.until { link.proving == 1 }
        link.prove(answers)

        #expect(await heard.value == answers)
    }

    /// With no proof under way, a link that is there and not in doubt stands
    /// proven, and a way that never had a link knows nothing of one.
    @Test func withoutAProofUnderWayTheAnswerComesAtOnce() async throws {
        let agent = bench.asker()

        #expect(await agent.whenProven() == false)

        await bench.open(agent)

        #expect(await agent.whenProven())
    }

    /// Nobody waits for a link that is gone: one whose machine is reached otherwise
    /// now or was removed while it proves itself, and one whose app is left, says
    /// so at once, before the machine answered.
    @Test(arguments: ["the machine is changed", "the machine is removed", "the app is left"])
    func aLinkThatIsNoMoreTheConnectionsIsNotProven(how: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        agent.doubt()
        await bench.until { link.proving == 1 }

        let heard = Task {
            await agent.whenProven()
        }

        // It waits, before the link goes.
        await bench.until { agent.awaitingTheProof == 1 }

        switch how {
        case "the machine is changed":
            bench.renew()

        case "the machine is removed":
            bench.connections.execute(.end(connection: 1))

        default:
            bench.leave()
        }

        #expect(await heard.value == false)

        // The machine had answered nothing.
        #expect(link.proofs == [ConnectionTimes().proof])
    }

    /// Two wait for one proof, and both hear what it came to.
    @Test(arguments: [true, false])
    func twoThatWaitForOneProofBothHearIt(answers: Bool) async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let link = await bench.open(agent)

        _ = await tab.whenOpen()

        agent.doubt()
        tab.doubt()
        await bench.until { link.proving == 1 }

        let first = Task {
            await agent.whenProven()
        }

        let second = Task {
            await tab.whenProven()
        }

        await bench.until { agent.awaitingTheProof == 2 }

        link.prove(answers)

        #expect(await first.value == answers)
        #expect(await second.value == answers)
        #expect(link.proofs == [ConnectionTimes().proof])
    }

    /// A doubt about a link that is not the one there now is about nothing: the way
    /// that rode the old link is told so, whatever the new one does.
    @Test func ofALinkThatWasReplacedNothingIsKnown() async throws {
        let old = bench.asker()
        let first = await bench.open(old)

        old.doubt()
        await bench.until { first.proving == 1 }
        first.prove(false)
        await bench.until { bench.reports.last == .unproven }

        let new = bench.asker()

        await bench.open(new)

        #expect(await old.whenProven() == false)
        #expect(await new.whenProven())
    }
}
