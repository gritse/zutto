//
//  RealConnectionTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// A machine's connection for real: the engine as whoever follows a machine's agent
/// and a tab's client use it (`MachineConnection`), over the network to an `sshd` of
/// the test's own on 127.0.0.1, and what the store says of the machine meanwhile.
/// Time is the system's here, and what is measured is given room.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(2)))
struct RealConnectionTests {
    /// A machine that is connected, with what the test plays around it.
    private struct Connected {
        let sshd: TestSSHD
        let store: ZuttoStore
        let machine: Machine
        let background: FakeBackgroundTime
        let network: FakeNetworkWatch

        var id: Machine.ID {
            machine.id
        }

        @MainActor var phase: ConnectionPhase? {
            store.state.connections.records[id]?.phase
        }

        /// A way to the machine for one who asks.
        @MainActor func asker() throws -> PhoneAsker {
            try #require(store.connections.asker(for: id))
        }
    }

    /// Adds the server as a machine to a store of the test's own, trusts its host key
    /// and puts the phone's key there, and waits until it is connected.
    private func connected(options: [String] = [], times: ConnectionTimes = ConnectionTimes()) async throws -> Connected {
        let sshd = try TestSSHD(options: options)
        let background = FakeBackgroundTime()
        let network = FakeNetworkWatch()

        let store = ZuttoStore(services: .real(
            keeping: sshd.kept,
            limits: SSHLimits(connecting: .seconds(5), login: .seconds(5)),
            times: times,
            background: background,
            network: network
        ))

        // After every action the state and the connections that carry it out say the same.
        store.afterSend = { [weak store] in
            for disagreement in store?.disagreements ?? [] {
                Issue.record("the state and the connections disagree: \(disagreement)")
            }
        }

        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        guard case .ready(let line) = store.phoneKey else {
            throw TestSSHD.Failure(what: "the store has no key: \(store.phoneKey)")
        }

        try sshd.authorize([line])

        var draft = MachineDraft()

        draft.name = "This Mac"
        draft.host = "127.0.0.1"
        draft.port = String(sshd.port)
        draft.user = sshd.user
        draft.system = .mac

        let id = try #require(store.addAndSave(draft))
        let machine = try #require(store.machine(id))

        #expect(await eventually { machine.hostKeyQuestion != nil })

        store.trust(try #require(machine.hostKeyQuestion))

        #expect(await eventually { machine.standing == .loggedInWithoutZutto })

        return Connected(sshd: sshd, store: store, machine: machine, background: background, network: network)
    }

    /// Waits until something holds on the main actor.
    private func eventually(within limit: Duration = .seconds(20), _ holds: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit

        while !holds() {
            if ContinuousClock.now >= end {
                return false
            }

            try? await Task.sleep(for: .milliseconds(10))
        }

        return true
    }

    /// Sends a program text and reads as much back.
    private func echo(_ text: String, through program: any MachineProgram) async -> String {
        let transport = program.transport
        var back: [UInt8] = []

        transport.send(Array(text.utf8))

        for await bytes in transport.received {
            back += bytes

            if back.count >= text.utf8.count {
                break
            }
        }

        return String(decoding: back, as: UTF8.self)
    }

    /// Everything a program prints until its output ends.
    private func output(of program: any MachineProgram) async -> String {
        var printed: [UInt8] = []

        for await bytes in program.transport.received {
            printed += bytes
        }

        return String(decoding: printed, as: UTF8.self)
    }

    /// Files of a message, kept by the line the app runs, with the Mac's own shell and
    /// tools: the folder is the account's, as it is for a paste of the Mac app's.
    @Test func filesAreKeptThereWholeAndRemovedAgain() async throws {
        let made = try await connected()
        let upload = FileUpload(way: try made.asker(), timing: SystemTiming())
        let picture = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
        var paths: [String] = []

        try FileManager.default.createDirectory(at: made.sshd.kept, withIntermediateDirectories: true)

        for (name, bytes) in [("IMG 1.PNG", picture), ("Отчёт 2026.pdf", Data("text".utf8)), ("empty.txt", Data())] {
            let file = made.sshd.kept.appending(path: name)

            try bytes.write(to: file)

            var parts: [Double] = []
            let path = try await upload.keep(MessageAttachment(file: file, name: name)) { parts.append($0) }.get()

            #expect(try Data(contentsOf: URL(filePath: path)) == bytes)
            #expect(parts == parts.sorted())
            #expect(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int == 0o600)

            paths.append(path)
        }

        #expect(paths[0].contains("/zutto-images/image-"))
        #expect(paths[0].hasSuffix(".png"))
        #expect(paths[1].contains("/zutto-images/file-"))
        #expect(paths[1].contains("-otcet-2026-"))
        #expect(paths[1].hasSuffix(".pdf"))

        // The link carried it all, and is there still.
        #expect(made.sshd.logins == 1)

        upload.remove(paths)

        #expect(await eventually { paths.allSatisfy { !FileManager.default.fileExists(atPath: $0) } })
    }

    @Test func aFileThatIsStoppedHalfwayLeavesNothingThere() async throws {
        let made = try await connected()
        let upload = FileUpload(way: try made.asker(), timing: SystemTiming())
        let file = made.sshd.kept.appending(path: "large.png")

        try FileManager.default.createDirectory(at: made.sshd.kept, withIntermediateDirectories: true)
        try Data(count: 12_000_000).write(to: file)

        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: "zutto-images").path
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
        var part = 0.0

        let task = Task {
            await upload.keep(MessageAttachment(file: file, name: "large.png")) { part = $0 }
        }

        #expect(await eventually { part > 0 })
        task.cancel()

        guard case .failure(let failure) = await task.value else {
            Issue.record("it was sent whole before it was stopped")

            return
        }

        #expect(failure.kind == .lost)
        #expect(await eventually { Set((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).subtracting(before).isEmpty })
    }

    @Test func severalWhoAskShareOneLink() async throws {
        let made = try await connected()

        #expect(made.sshd.logins == 1)

        // The app is left and comes back, and three ask at once with the store.
        made.store.enteredBackground()

        #expect(await eventually { made.sshd.connections.isEmpty })

        made.store.becameActive()

        let askers = [try made.asker(), try made.asker(), try made.asker()]

        async let first = askers[0].whenOpen()
        async let second = askers[1].whenOpen()
        async let third = askers[2].whenOpen()

        #expect(await first == nil)
        #expect(await second == nil)
        #expect(await third == nil)

        // One try, and one login on the machine, for all four.
        #expect(made.sshd.logins == 2)
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })

        // Each runs a program of its own on the one link, and each has its own input and output.
        var programs: [any MachineProgram] = []

        for asker in askers {
            programs.append(try await asker.run(line: "cat"))
        }

        for (number, program) in programs.enumerated() {
            #expect(await echo("program \(number)\n", through: program) == "program \(number)\n")
        }

        #expect(made.sshd.logins == 2)

        for program in programs {
            program.transport.close()

            #expect(await program.ending(within: .seconds(5)).how == .exited(0))
        }
    }

    @Test func aServerThatRefusesOneMoreProgramSaysSoAndTheLinkStays() async throws {
        let made = try await connected(options: ["MaxSessions 1"])
        let agent = try made.asker()
        let tab = try made.asker()

        #expect(await agent.whenOpen() == nil)
        #expect(await tab.whenOpen() == nil)

        let first = try await agent.run(line: "cat")

        #expect(await echo("one\n", through: first) == "one\n")

        await #expect(throws: SessionLaunchError.sessionsRefused) {
            try await tab.run(line: "cat")
        }

        // Nothing is in doubt, and the program that rides the link goes on.
        #expect(made.phase == .open)
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(await echo("two\n", through: first) == "two\n")
        #expect(made.sshd.logins == 1)

        // Once the first is over, the machine takes the next. It says a program's
        // status before it frees the program's place, so for a moment it may refuse
        // one more still: it is asked again for two seconds while it does.
        first.transport.close()

        #expect(await first.ending(within: .seconds(5)).how == .exited(0))

        let asked = ContinuousClock.now
        var second: (any MachineProgram)?

        while second == nil {
            do {
                second = try await tab.run(line: "cat")
            } catch SessionLaunchError.sessionsRefused where ContinuousClock.now - asked < .seconds(2) {
                try await Task.sleep(for: .milliseconds(50))
            }
        }

        #expect(await echo("three\n", through: try #require(second)) == "three\n")
        #expect(made.sshd.logins == 1)
    }

    /// A machine that stops answering: the doubt of whoever rode the link has it
    /// proven, and it is ended when the proof's three seconds are over.
    @Test func aServerThatStopsAnsweringIsEndedWhenTheProofFails() async throws {
        let made = try await connected()
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "cat")

        #expect(await echo("before\n", through: program) == "before\n")

        made.sshd.signalConnections(SIGSTOP)

        let doubted = ContinuousClock.now

        agent.doubt()

        #expect(made.phase == .doubted)
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(await eventually { made.phase == .unproven })

        let took = ContinuousClock.now - doubted

        #expect(took > .milliseconds(2500) && took < .seconds(5), "the proof took \(took)")

        // The machine has no Zutto, and nothing tries again: that lasts, whatever happened to the link since.
        #expect(made.machine.standing == .loggedInWithoutZutto)

        // The program was closed here with its link: nothing is known of it, and it is no cut.
        #expect(await program.ending(within: .seconds(1)).how == .unknown)

        // Nothing is tried again by itself.
        try await Task.sleep(for: .milliseconds(500))

        #expect(made.sshd.logins == 1)

        // The machine answers again, and the person's try connects anew.
        made.sshd.signalConnections(SIGCONT)
        made.store.tryAgain(made.id)

        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(made.sshd.logins == 2)
    }

    /// The same machine, when a program is asked of it: no answer within the limit
    /// of `run` puts the link in doubt by itself.
    @Test func aProgramAStoppedServerDoesNotStartPutsTheLinkInDoubt() async throws {
        let made = try await connected(times: ConnectionTimes(run: .seconds(1), proof: .seconds(1)))
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        made.sshd.signalConnections(SIGSTOP)

        let asked = ContinuousClock.now

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "programNotStarted")) {
            try await agent.run(line: "cat")
        }

        let took = ContinuousClock.now - asked

        #expect(took > .milliseconds(800) && took < .seconds(3), "running took \(took)")
        #expect(await eventually { made.phase == .unproven })
        #expect(made.machine.standing == .loggedInWithoutZutto)
    }

    /// A doubt of a machine that answers costs one question, and ends nothing.
    @Test func aDoubtOfAMachineThatAnswersEndsNothing() async throws {
        let made = try await connected()
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "cat")

        agent.doubt()

        // The proof is under way at once, and the machine's answer ends it.
        #expect(made.phase == .doubted)
        #expect(await eventually { made.phase == .open })
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(await echo("after\n", through: program) == "after\n")
        #expect(made.sshd.logins == 1)
    }

    @Test func aServerThatEndsTheConnectionIsKnownAtOnce() async throws {
        let made = try await connected()
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "cat")

        #expect(await echo("before\n", through: program) == "before\n")

        made.sshd.signalConnections(SIGKILL)

        #expect(await eventually(within: .seconds(5)) {
            if case .failed(.ended) = made.phase {
                true
            } else {
                false
            }
        })

        #expect(made.machine.standing == .loggedInWithoutZutto)

        guard case .failed(.ended(let end)) = made.phase else {
            Issue.record("the connection is \(String(describing: made.phase))")

            return
        }

        #expect(end != .closedHere)

        // What rode it was cut off, and says why in the engine's words.
        let ending = await program.ending(within: .seconds(2))

        #expect(ending.how == .cutShort)
        #expect(ending.said == "the connection to the machine ended")

        // Asked to run on the link that is gone, nothing is run; asked for the connection, another is made.
        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionLost")) {
            try await agent.run(line: "cat")
        }

        #expect(await agent.whenOpen() == nil)
        #expect(made.sshd.logins == 2)
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
    }

    /// A program that is ended on the machine without a status is cut short, and its
    /// link stays.
    @Test func aProgramThatASignalEndsIsCutShortAndTheLinkStays() async throws {
        let made = try await connected()
        let agent = try made.asker()
        let file = made.sshd.file("program.pid")

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "echo $$ > '\(file.path)'; exec sleep 300")

        #expect(await eventually { (try? String(contentsOf: file, encoding: .utf8))?.hasSuffix("\n") == true })

        let process = try #require(pid_t(try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))

        kill(process, SIGKILL)

        let ending = await program.ending(within: .seconds(5))

        #expect(ending.how == .cutShort)
        #expect(ending.said == "a signal ended the program on the machine")
        #expect(made.phase == .open)

        let next = try await agent.run(line: "cat")

        #expect(await echo("after\n", through: next) == "after\n")
        #expect(made.sshd.logins == 1)
    }

    @Test func aProgramsStatusIsSaidWithWhatItWrote() async throws {
        let made = try await connected()
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        let failing = try await agent.run(line: "echo printed; echo complained >&2; exit 3")

        #expect(await output(of: failing) == "printed\n")

        let ending = await failing.ending(within: .seconds(5))

        #expect(ending.how == .exited(3))
        #expect(ending.said == "complained\n")

        // A program the machine's shell does not find ends with the shell's status.
        let missing = try await agent.run(line: "zutto-no-such-program-of-a-test")

        #expect(await output(of: missing).isEmpty)
        #expect(await missing.ending(within: .seconds(5)).how == .exited(127))

        // And one whose input is ended here ends with its own.
        let closed = try await agent.run(line: "cat")

        closed.transport.close()

        #expect(await closed.ending(within: .seconds(5)).how == .exited(0))
    }

    /// Leaving for real: the machine has no connection of the phone's left within
    /// the two seconds, and the return makes another.
    @Test func leavingClosesTheLinkOnTheMachineAndTheReturnMakesAnother() async throws {
        let made = try await connected()
        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "cat")

        #expect(await echo("before\n", through: program) == "before\n")
        #expect(!made.sshd.connections.isEmpty)

        let left = ContinuousClock.now

        made.store.enteredBackground()

        #expect(made.background.begun == 1)
        #expect(made.machine.standing == .connecting(.reaching))
        #expect(await agent.whenOpen() == .hostNotReached(reason: "away"))
        #expect(await eventually(within: .seconds(5)) { made.sshd.connections.isEmpty })

        let took = ContinuousClock.now - left

        #expect(took < .milliseconds(2500), "the machine kept the connection for \(took)")
        #expect(await eventually { made.background.ended == 1 })
        #expect(await program.ending(within: .seconds(2)).how != .cutShort)

        // Away, nothing connects.
        try await Task.sleep(for: .milliseconds(500))

        #expect(made.sshd.logins == 1)

        made.store.becameActive()

        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(made.sshd.logins == 2)

        // Whoever asked before asks again, and rides the new link.
        #expect(await agent.whenOpen() == nil)

        let next = try await agent.run(line: "cat")

        #expect(await echo("after\n", through: next) == "after\n")
        #expect(made.sshd.logins == 2)
    }

    /// What a program was sent and closed behind a moment before the app is left
    /// arrives on the machine: the link is closed only behind the machine's word that
    /// the program ended, which it says once the program read everything. That the
    /// bytes left the phone is not enough, as the machine ends a program with its
    /// link, whatever waits there unread. The program reads nothing for a second, so
    /// most of it still waits here when the app is left.
    ///
    /// This is about the order, so the leaving has more than its two seconds here,
    /// which a busy machine may need for 16 MiB; the limit itself is tried on the
    /// played link.
    @Test func whatWasSentAMomentBeforeLeavingArrives() async throws {
        let made = try await connected(times: ConnectionTimes(leaving: .seconds(15)))
        let agent = try made.asker()
        let file = made.sshd.file("sent")
        let sent = [UInt8](repeating: UInt8(ascii: "z"), count: 16 << 20)

        #expect(await agent.whenOpen() == nil)

        let program = try await agent.run(line: "sleep 1; cat > '\(file.path)'")

        program.transport.send(sent)
        program.transport.close()

        // A few turns of the main actor pass between the close and the leaving, as
        // between a tab's last word and the app's being left.
        for _ in 0..<5 {
            await Task.yield()
        }

        made.store.enteredBackground()

        try await Task.sleep(for: .milliseconds(300))

        #expect(made.background.isHeld)
        #expect(!made.sshd.connections.isEmpty)
        #expect(await eventually { made.background.ended == 1 })

        // The time was given back behind the program's end: everything is there by then.
        #expect((try? Data(contentsOf: file))?.count == sent.count)
        #expect(await eventually { made.sshd.connections.isEmpty })
    }

    /// A short message right before the app is left, ten times: each is on the machine
    /// when the time is given back, within the leaving's own two seconds, and the link
    /// was closed in order behind it.
    @Test func aMessageRightBeforeLeavingArrivesEveryTime() async throws {
        let made = try await connected()

        for run in 1...10 {
            let agent = try made.asker()
            let file = made.sshd.file("message-\(run)")
            let message = "the last words before leaving, \(run)\n"

            #expect(await agent.whenOpen() == nil)

            let program = try await agent.run(line: "cat >> '\(file.path)'")

            program.transport.send(Array(message.utf8))
            program.transport.close()

            for _ in 0..<5 {
                await Task.yield()
            }

            let left = ContinuousClock.now

            made.store.enteredBackground()

            #expect(await eventually { made.background.ended == run })
            #expect(text(of: file) == message, "run \(run)")
            #expect(ContinuousClock.now - left < .seconds(2), "run \(run): leaving took \(ContinuousClock.now - left)")
            #expect(await eventually { made.sshd.connections.isEmpty })

            made.store.becameActive()

            #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        }
    }

    /// What was typed into a link that then did not prove itself does not arrive
    /// later, ten times: the machine's server stands still, so its system takes what
    /// is typed and the proof fails; the link is given up; and when the server runs
    /// on, it ends without handing the program anything. The phone would have said
    /// by then that what was typed is in doubt.
    @Test func whatWasTypedIntoALinkThatDidNotProveItselfDoesNotArriveLater() async throws {
        let made = try await connected(times: ConnectionTimes(proof: .milliseconds(500)))

        for run in 1...10 {
            let agent = try made.asker()
            let file = made.sshd.file("typed-\(run)")

            #expect(await agent.whenOpen() == nil)

            let program = try await agent.run(line: "cat >> '\(file.path)'")

            program.transport.send(Array("before\n".utf8))

            #expect(await eventually { text(of: file) == "before\n" })

            made.sshd.signalConnections(SIGSTOP)
            program.transport.send(Array("yes\n".utf8))
            agent.doubt()

            #expect(await eventually { made.phase == .unproven })

            // The machine stands still a little longer than the phone waited. One
            // that runs on in the very moment the link is given up still takes what
            // was typed, then and not later.
            try await Task.sleep(for: .milliseconds(300))
            made.sshd.signalConnections(SIGCONT)

            // The server's side read all of it and is gone, the program too: nothing
            // is left there that could still hand on what was typed.
            #expect(await eventually { made.sshd.connections.isEmpty }, "run \(run)")
            #expect(text(of: file) == "before\n", "run \(run)")

            made.store.tryAgain(made.id)

            #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        }
    }

    /// The same when the app is left over a machine that stands still, ten times:
    /// the machine does not say in the leaving's time that the program read its last
    /// words, so the link is given up, and they do not arrive when it runs on. Here
    /// the leaving has half a second.
    @Test func whatTheLeavingCouldNotDeliverInItsTimeDoesNotArriveLater() async throws {
        let made = try await connected(times: ConnectionTimes(leaving: .milliseconds(500)))

        for run in 1...10 {
            let agent = try made.asker()
            let file = made.sshd.file("left-\(run)")

            #expect(await agent.whenOpen() == nil)

            let program = try await agent.run(line: "cat >> '\(file.path)'")

            program.transport.send(Array("before\n".utf8))

            #expect(await eventually { text(of: file) == "before\n" })

            made.sshd.signalConnections(SIGSTOP)
            program.transport.send(Array("yes\n".utf8))
            program.transport.close()

            for _ in 0..<5 {
                await Task.yield()
            }

            made.store.enteredBackground()

            #expect(await eventually { made.background.ended == run })
            #expect(text(of: file) == "before\n", "run \(run)")

            try await Task.sleep(for: .milliseconds(300))
            made.sshd.signalConnections(SIGCONT)

            #expect(await eventually { made.sshd.connections.isEmpty }, "run \(run)")
            #expect(text(of: file) == "before\n", "run \(run)")

            made.store.becameActive()

            #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        }
    }

    private func text(of file: URL) -> String {
        (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    /// A link nothing rides is let go, here after a second, and the machine stays
    /// connected: whoever asks next has the link made again.
    @Test func aLinkNothingRidesIsLetGoAndMadeAgainForWhoAsks() async throws {
        let made = try await connected(times: ConnectionTimes(idle: .seconds(1)))

        #expect(await eventually(within: .seconds(5)) { made.phase == .resting })
        #expect(await eventually { made.machine.standing == .loggedInWithoutZutto })
        #expect(await eventually(within: .seconds(5)) { made.sshd.connections.isEmpty })

        let agent = try made.asker()

        #expect(await agent.whenOpen() == nil)
        #expect(made.phase == .open)
        #expect(made.sshd.logins == 2)

        // While a program rides it, it is kept.
        let program = try await agent.run(line: "cat")

        try await Task.sleep(for: .seconds(2))

        #expect(made.phase == .open)
        #expect(await echo("still\n", through: program) == "still\n")
    }

    /// The network changed under the app in front: the link there is has to answer.
    @Test func aChangeOfTheNetworkHasTheLinkProven() async throws {
        let made = try await connected()

        made.network.change()

        #expect(made.phase == .doubted)
        #expect(await eventually { made.phase == .open })
        #expect(made.sshd.logins == 1)
    }
}
#endif
