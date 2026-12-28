//
//  TabAskerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// What an attach that was closed says of what was typed into it
/// (`TabAsker.endedInOrder`), on a played link: the machine's word of the program's
/// end settles it, and a machine that says nothing in time has its link prove itself
/// before anything is told. A link that does not is in doubt; one that does is asked
/// once more, so that a machine which only stood still for a moment puts nothing in
/// doubt; and nothing waits for a link the app left.
@MainActor
struct TabAskerTests {
    private let bench = ConnectionBench()

    /// How long the machine has to say how the program ended, each time.
    private static let ending = TabTimes().ending

    /// What an answer that is waited for came to, once it is there.
    private final class Verdict {
        var isInOrder: Bool?
    }

    /// An attach whose program was sent something and then closed here, as one that
    /// is let go of, on a machine that does not say how the program ended until the
    /// test does.
    private func closed() async throws -> (asker: TabAsker, link: FakeSSHLink, played: FakeSSHProgram) {
        let way = bench.asker()
        let link = await bench.open(way)
        let asker = TabAsker(way)
        let program = try await asker.run(.attach("/tmp/zutto/first", on: .linux, of: .debug))
        let played = try #require(link.programs.first)

        played.holdItsEnd()
        program.transport.send(Array("yes\n".utf8))
        program.transport.close()

        // The program itself waits for its end, as long as a closed one has.
        await bench.until { played.waitingForItsEnd(within: SSHLimits().closing) == 1 }

        return (asker, link, played)
    }

    /// Asks how the attach ended, and waits until the machine is asked.
    private func asked(_ asker: TabAsker, of played: FakeSSHProgram) async -> (verdict: Verdict, task: Task<Void, Never>) {
        let verdict = Verdict()

        let task = Task {
            verdict.isInOrder = await asker.endedInOrder(within: Self.ending)
        }

        await bench.until { played.waitingForItsEnd(within: Self.ending) == 1 }

        return (verdict, task)
    }

    /// The machine said nothing in the time it had, and its link is being proven.
    private func silent(_ played: FakeSSHProgram, on link: FakeSSHLink) async {
        played.runOutOfTime(of: Self.ending)
        await bench.until { link.proving == 1 }
    }

    // MARK: The machine's word in time

    /// As on a network that works: the ordinary end settles it, and nothing is proven.
    @Test func theOrdinaryEndInTimeSettlesItAndProvesNothing() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        played.end(.exited(SessionExitStatus.done))
        await task.value

        #expect(verdict.isInOrder == true)
        #expect(link.proofs.isEmpty)
        #expect(bench.reports == [.trying, .opened])
    }

    /// Another status is the machine's word too, and says that it did not end so.
    @Test func anotherStatusInTimeIsInDoubtAndProvesNothing() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        played.end(.exited(3))
        await task.value

        #expect(verdict.isInOrder == false)
        #expect(link.proofs.isEmpty)
    }

    // MARK: A machine that said nothing in time

    /// A machine that stood still for a moment: nothing is told while its link
    /// proves itself, the proof passes when it runs on, and the program's end comes
    /// right behind it. What was typed arrived, and nothing is in doubt.
    @Test func aMachineThatStoodStillForAMomentPutsNothingInDoubt() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        #expect(link.proofs.isEmpty)

        await silent(played, on: link)

        // Held: no answer while the link proves itself.
        try await Task.sleep(for: .milliseconds(20))

        #expect(verdict.isInOrder == nil)
        #expect(link.proofs == [ConnectionTimes().proof])

        link.prove(true)

        // The machine is asked once more, for as long.
        await bench.until { played.waitingForItsEnd(within: Self.ending) == 1 }

        #expect(verdict.isInOrder == nil)

        played.end(.exited(SessionExitStatus.done))
        await task.value

        #expect(verdict.isInOrder == true)
        #expect(played.asked == [SSHLimits().closing, Self.ending, Self.ending])

        // The link is kept, and proven once.
        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(link.proofs == [ConnectionTimes().proof])
        #expect(bench.reports == [.trying, .opened, .doubted, .proven])
    }

    /// A link that does not prove itself is given up, and what was typed is in
    /// doubt: told only then, not while the proof was under way.
    @Test func aLinkThatDoesNotProveItselfIsInDoubt() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)

        try await Task.sleep(for: .milliseconds(20))

        #expect(verdict.isInOrder == nil)

        link.prove(false)
        await task.value

        #expect(verdict.isInOrder == false)
        #expect(link.isGivenUp)
        #expect(bench.reports == [.trying, .opened, .doubted, .unproven])

        // Nothing was asked of a link that is gone.
        #expect(played.asked == [SSHLimits().closing, Self.ending])
    }

    /// A link that proves itself says that the machine read what was sent, and not
    /// that the program did: when the machine says nothing of the program's end the
    /// second time either, what was typed is in doubt.
    @Test func aProofAloneSettlesNothing() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)
        link.prove(true)
        await bench.until { played.waitingForItsEnd(within: Self.ending) == 1 }

        #expect(verdict.isInOrder == nil)

        played.runOutOfTime(of: Self.ending)
        await task.value

        #expect(verdict.isInOrder == false)
        #expect(!link.isClosed)

        // The program's own wait is not left behind.
        played.end(.exited(SessionExitStatus.done))
    }

    /// Nor does another status behind the proof.
    @Test func anotherStatusBehindTheProofIsInDoubt() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)
        link.prove(true)
        await bench.until { played.waitingForItsEnd(within: Self.ending) == 1 }

        played.end(.exited(3))
        await task.value

        #expect(verdict.isInOrder == false)
    }

    // MARK: The app is left meanwhile

    /// Left while the machine is asked the first time: the answer is the machine's
    /// word when that comes while the leaving waits for it, and a doubt when the
    /// link is given up without it. Nothing is proven for an app that is away.
    @Test(arguments: [true, false])
    func leftWhileTheMachineIsAskedItIsTheMachinesWordOrADoubt(answers: Bool) async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        bench.leave()

        try await Task.sleep(for: .milliseconds(20))

        #expect(verdict.isInOrder == nil)

        if answers {
            played.end(.exited(SessionExitStatus.done))
        } else {
            played.runOutOfTime()
        }

        await task.value
        await bench.until { bench.closings == 1 }

        #expect(verdict.isInOrder == answers)
        #expect(link.proofs.isEmpty)
        #expect(link.isGivenUp == !answers)
    }

    /// Left while the link proves itself: what was typed is in doubt at once, before
    /// the machine answered anything, as nothing proves the link of an app that is
    /// away. The link is given up.
    @Test func leftWhileTheLinkProvesItselfItIsInDoubtAtOnce() async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)

        #expect(verdict.isInOrder == nil)

        bench.leave()
        await task.value

        #expect(verdict.isInOrder == false)

        // The machine has said nothing by then, of the proof or of the program.
        #expect(played.waitingForItsEnd(within: SSHLimits().closing) == 1)
        #expect(played.asked == [SSHLimits().closing, Self.ending])

        played.runOutOfTime()
        await bench.until { bench.closings == 1 }

        #expect(link.isGivenUp)
    }

    /// Left while the machine is asked the second time, behind a proof that passed:
    /// the machine's word still settles it while the leaving waits for it, and the
    /// link is closed in order behind it; without it the link is given up, and what
    /// was typed is in doubt.
    @Test(arguments: [true, false])
    func leftBehindAProofThatPassedItIsTheMachinesWordOrADoubt(answers: Bool) async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)
        link.prove(true)
        await bench.until { played.waitingForItsEnd(within: Self.ending) == 1 }

        bench.leave()

        try await Task.sleep(for: .milliseconds(20))

        #expect(verdict.isInOrder == nil)

        if answers {
            played.end(.exited(SessionExitStatus.done))
        } else {
            played.runOutOfTime()
        }

        await task.value
        await bench.until { bench.closings == 1 }

        #expect(verdict.isInOrder == answers)
        #expect(link.isGivenUp == !answers)
    }

    /// The machine is reached otherwise now, or was removed, while the link proves
    /// itself: what was typed is in doubt at once, and nothing waits for a
    /// connection that is over.
    @Test(arguments: ["changed", "removed"])
    func theMachineIsChangedOrRemovedWhileTheLinkProvesItself(how: String) async throws {
        let (asker, link, played) = try await closed()
        let (verdict, task) = await asked(asker, of: played)

        await silent(played, on: link)

        #expect(verdict.isInOrder == nil)

        if how == "changed" {
            bench.renew()
        } else {
            bench.connections.execute(.end(connection: 1))
        }

        await task.value

        #expect(verdict.isInOrder == false)
        #expect(link.isGivenUp)
        #expect(played.asked == [SSHLimits().closing, Self.ending])
    }

    // MARK: What a tab's client says

    /// Each attach's `hello` names the phone, keeps another Zutto's window unless the
    /// person takes the tab back, and says how many bytes of the tab's pictures the phone
    /// takes: 2 MiB, which is below what the Mac app takes. Nothing is run for a session
    /// whose socket is not known.
    @Test(arguments: [false, true])
    func theHelloOfAnAttachSaysHowManyBytesOfPicturesThePhoneTakes(takingBack: Bool) throws {
        let clients = PhoneTabClients(connections: bench.connections, build: .debug, hello: .seconds(15))

        let attach = TabAttach(
            number: 1,
            tab: WorkspaceTab.ID(machine: ConnectionBench.machine, session: "00000000-0000-4000-8000-0000000000A1"),
            socket: nil,
            system: .linux,
            zutto: "this phone",
            takingBack: takingBack,
            surface: 1
        )

        let client = try #require(clients.client(for: attach) as? SessionClient)

        #expect(client.hello == WireHello.current.naming(zutto: "this phone", keepingOthers: !takingBack).taking(pictureBytes: 2 << 20))
        #expect(PhoneTabClients.pictureBytes < WireHello.mostPictureBytes)
    }

    // MARK: An attach that never ran

    @Test func anAttachWhoseProgramNeverRanIsInDoubt() async {
        let asker = TabAsker(bench.asker())

        #expect(await asker.endedInOrder(within: Self.ending) == false)
    }
}
