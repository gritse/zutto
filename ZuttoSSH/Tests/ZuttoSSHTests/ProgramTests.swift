//
//  ProgramTests.swift
//  Zutto
//

import Testing
import ZuttoSSH

/// Programs on a connection, against the test's own server, which can be made to say
/// what a real one says only by chance: a status before the output, no status at all,
/// a refusal, nothing.
@Suite(.timeLimit(.minutes(3)))
struct ProgramTests {
    /// A server and a connection to it.
    private func connect(channels: Int = 10, limits: SSHLimits = .short) async throws -> (TestServer, any SSHLink) {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]), channels: channels)
        let link = try await SSHConnector().link(to: server.server(hostKey: server.hostKey), as: key, limits: limits)

        return (server, link)
    }

    private func trouble(running command: String, on link: any SSHLink, within limit: Duration = .seconds(2)) async -> SSHTrouble? {
        do {
            let program = try await link.run(command, within: limit)

            program.close()

            return nil
        } catch {
            return error
        }
    }

    @Test func outputStandardErrorAndStatusArrive() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("print out err 7", within: .seconds(2))

        #expect(await output(of: program) == "out")
        #expect(await program.ended(within: .seconds(2)) == .exited(7))
        #expect(program.said == "err")

        link.close()
        await server.stop()
    }

    @Test func aProgramEndedByASignalSaysWhich() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("signal TERM", within: .seconds(2))

        #expect(await program.ended(within: .seconds(2)) == .signalled("TERM"))

        link.close()
        await server.stop()
    }

    /// A signal's name is a text of the machine's choosing: what is kept of it is
    /// short and controls no terminal.
    @Test func aSignalsNameOfTheMachinesChoosingIsCutAndCleaned() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("signal-with-a-text", within: .seconds(2))

        guard case .signalled(let name) = await program.ended(within: .seconds(2)) else {
            Issue.record("it did not say a signal")

            return
        }

        #expect(name.hasPrefix("KILL[31mlogged in as root"))
        #expect(name.count == 200)
        #expect(name.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7f })

        link.close()
        await server.stop()
    }

    /// Once the end is known, the output is whole: what comes after the status is
    /// waited for.
    @Test func outputThatComesAfterTheStatusIsStillHandedOver() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("status-first late", within: .seconds(2))
        let printed = Collected(program)

        #expect(await program.ended(within: .seconds(2)) == .exited(3))
        #expect(await eventually { printed.isOver })
        #expect(printed.text == "late")

        link.close()
        await server.stop()
    }

    @Test func aChannelClosedWithoutAStatusSaysSo() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("no-status words", within: .seconds(2))

        #expect(await output(of: program) == "words")
        #expect(await program.ended(within: .seconds(2)) == .noStatus)

        link.close()
        await server.stop()
    }

    /// Two megabytes of standard error: the first 16 KB are kept, the rest is read
    /// and dropped, so that the program is not held up by it.
    @Test func standardErrorIsKeptUpToItsLimit() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("complain 2000000", within: .seconds(2))

        #expect(await program.ended(within: .seconds(5)) == .exited(0))
        #expect(program.said.utf8.count == 16 << 10)

        link.close()
        await server.stop()
    }

    @Test func aCommandTheMachineRefusesIsToldApartFromAChannelItRefuses() async throws {
        let (server, link) = try await connect(channels: 1)

        #expect(await trouble(running: "refuse", on: link) == .commandRefused)
        #expect(await eventually { server.programs == 0 })

        // One channel is taken, and the second is one too many: the first goes on.
        let first = try await link.run("echo", within: .seconds(2))

        #expect(await trouble(running: "echo", on: link) == .channelRefused)

        first.send(Array("still here".utf8))

        var echoed = ""

        for await chunk in first.received {
            echoed += String(decoding: chunk, as: UTF8.self)

            if echoed == "still here" {
                break
            }
        }

        #expect(echoed == "still here")
        #expect(await link.proves(within: .seconds(2)))

        link.close()
        await server.stop()
    }

    @Test func aMachineThatNeverSaysThatTheProgramRunsIsNotWaitedFor() async throws {
        let (server, link) = try await connect()
        let start = ContinuousClock.now

        #expect(await trouble(running: "silent", on: link, within: .milliseconds(500)) == .programNotStarted)
        #expect(ContinuousClock.now - start < .seconds(2))

        // The channel that was given up is closed, and the connection is as before.
        #expect(await eventually { server.programs == 0 })
        #expect(await trouble(running: "echo", on: link) == nil)

        link.close()
        await server.stop()
    }

    /// Its two thousand writes take half a second in a Simulator, and more than the
    /// second the short limits give a write on one that has just booted: it is not
    /// about that limit, so it has ten.
    @Test func whatIsSentArrivesInOrderAndTheStatusFollowsTheClose() async throws {
        let (server, link) = try await connect(limits: SSHLimits(connecting: .seconds(3), login: .seconds(2), write: .seconds(10), closing: .seconds(1)))
        let program = try await link.run("echo", within: .seconds(2))
        let echoed = Collected(program)
        var sent: [UInt8] = []

        let start = ContinuousClock.now

        for number in 0..<2000 {
            let line = Array("line \(number)\n".utf8)

            program.send(line)
            sent += line
        }

        await program.drained()

        let left = ContinuousClock.now - start

        #expect(await eventually { echoed.count == sent.count })

        // Said in every run, so that a pace that changes shows.
        print("timing: 2000 small writes left after \(left) and were echoed after \(ContinuousClock.now - start)")
        #expect(echoed.all == sent)

        // Still running: nothing ended it.
        #expect(await program.ended(within: .milliseconds(100)) == .notYet)

        program.close()

        #expect(await program.ended(within: .seconds(2)) == .exited(0))
        #expect(await eventually { echoed.isOver })

        // What is sent after the close is dropped, as the contract says, without harm.
        program.send(Array("too late".utf8))
        await program.drained()

        link.close()
        await server.stop()
    }

    /// 20 MB, read by a reader that stops for a while in the middle: all of it
    /// arrives in order, and what waits meanwhile waits on the machine.
    @Test func manyBytesArriveWholeForAReaderThatIsSlow() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("numbers 2000000", within: .seconds(2))
        var check = NumberedLines()
        var hasPaused = false

        for await chunk in program.received {
            check.take(chunk)

            if !hasPaused, check.count > 4 << 20 {
                hasPaused = true
                try await Task.sleep(for: .seconds(1))
            }
        }

        #expect(check.count == 20_000_000)
        #expect(check.isInOrder)
        #expect(await program.ended(within: .seconds(2)) == .exited(0))

        link.close()
        await server.stop()
    }

    /// A reader that does not read holds the server back: what the server could send
    /// is what waits here, about a megabyte, and what the channel's window takes,
    /// 8 MiB, and no more however long it waits. Read on, all of it arrives.
    @Test func aReaderThatDoesNotReadHoldsTheServerBack() async throws {
        let (server, link) = try await connect()
        let all = 32 << 20
        let program = try await link.run("fill \(all)", within: .seconds(2))

        // The server sends until it is held back, however long that takes on a busy
        // Mac: it has stopped once a second passed in which nothing more left it. A
        // server that is not held back stops too, when it has sent everything.
        var held = server.sent
        var hasStopped = false

        for _ in 0..<30 where !hasStopped {
            try await Task.sleep(for: .seconds(1))

            hasStopped = server.sent == held && held > 0
            held = server.sent
        }

        #expect(hasStopped, "the server still sends after 30 s")
        #expect(held >= 4 << 20, "the control: the server did send, \(held) bytes")
        #expect(held <= 12 << 20, "the server sent \(held) bytes to a reader that reads nothing")

        var count = 0

        for await chunk in program.received {
            count += chunk.count
        }

        #expect(count == all)
        #expect(server.sent == all)
        #expect(await program.ended(within: .seconds(2)) == .exited(7))

        link.close()
        await server.stop()
    }

    /// A program closed here while its output waited unread: the rest is read and
    /// dropped, so the program is not left blocked on what nobody takes, and says its
    /// status. The same when its reader went away without a close.
    @Test func aProgramWhoseOutputNobodyTakesAnyMoreStillEndsAndSaysItsStatus() async throws {
        let (server, link) = try await connect(limits: SSHLimits(closing: .seconds(60)))
        let all = 24 << 20

        let closed = try await link.run("fill \(all)", within: .seconds(2))

        // The buffer is full and the channel is no longer read.
        #expect(await eventually(within: .seconds(20)) { server.sent >= 4 << 20 })
        try await Task.sleep(for: .milliseconds(500))
        #expect(server.sent < all)

        closed.close()

        #expect(await closed.ended(within: .seconds(45)) == .exited(7))
        #expect(server.sent == all)

        let left = try await link.run("fill \(all)", within: .seconds(2))

        let reader = Task {
            for await _ in left.received {
                try? await Task.sleep(for: .seconds(30))
            }
        }

        #expect(await eventually(within: .seconds(20)) { server.sent >= all + (4 << 20) })
        try await Task.sleep(for: .milliseconds(500))
        #expect(server.sent < 2 * all)

        reader.cancel()

        #expect(await left.ended(within: .seconds(45)) == .exited(7))
        #expect(server.sent == 2 * all)

        link.close()
        await server.stop()
    }

    /// A program whose status the machine said keeps its channel, as one does that
    /// left a child holding its output. Not closed here it has not ended, as output
    /// may still come; closed here, the status is the answer at once, not that it was
    /// closed here, and its channel is let go of without waiting for the limit.
    @Test func aStatusTheMachineSaidIsTheAnswerAfterACloseWhileTheChannelIsOpen() async throws {
        let (server, link) = try await connect(limits: SSHLimits(closing: .seconds(20)))
        let program = try await link.run("status-and-stay 3", within: .seconds(2))

        #expect(await program.ended(within: .milliseconds(300)) == .notYet)
        #expect(server.programs == 1)

        program.close()

        #expect(await program.ended(within: .seconds(2)) == .exited(3))
        #expect(await eventually { server.programs == 0 })

        // The other way round: closed first, and the status comes while the channel
        // stays open.
        let closedFirst = try await link.run("stay-then-status 4", within: .seconds(2))

        closedFirst.close()

        #expect(await closedFirst.ended(within: .seconds(2)) == .exited(4))
        #expect(await eventually { server.programs == 0 })

        link.close()
        await server.stop()
    }

    /// A program nobody holds any more is closed, and one whose asker went away
    /// before it was handed over is closed too: neither is left on the machine.
    @Test func aProgramNobodyHoldsAndOneWhoseAskerWentAwayAreClosed() async throws {
        let (server, link) = try await connect()

        do {
            let program = try await link.run("echo", within: .seconds(2))

            #expect(server.programs == 1)
            #expect(await program.ended(within: .milliseconds(50)) == .notYet)
        }

        #expect(await eventually { server.programs == 0 })

        let asking = Task { () -> SSHTrouble? in
            // Cancelled before it asks, so whatever the start comes to, the task is
            // cancelled when it is done.
            while !Task.isCancelled {
                await Task.yield()
            }

            do throws(SSHTrouble) {
                _ = try await link.run("echo", within: .seconds(2))

                return nil
            } catch {
                return error
            }
        }

        asking.cancel()

        #expect(await asking.value == .cancelled)
        #expect(await eventually { server.programs == 0 })

        // The connection is as before.
        #expect(await trouble(running: "echo", on: link) == nil)

        link.close()
        await server.stop()
    }

    /// A program that never reads: what is sent fills its window, 2 MiB here, and
    /// the rest waits on this side. After the limit the program is ended and says
    /// why, and nobody who waits for the bytes to leave waits for ever.
    @Test func bytesThatCannotLeaveEndTheirProgramWhenTheLimitRunsOut() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("deaf", within: .seconds(2))
        let megabyte = [UInt8](repeating: 0x2e, count: 1 << 20)
        let start = ContinuousClock.now

        for _ in 0..<4 {
            program.send(megabyte)
        }

        await program.drained()

        #expect(ContinuousClock.now - start < .seconds(4))
        #expect(await program.ended(within: .seconds(1)) == .cutOff(.writeStuck))

        // The connection is none the worse for it. What the window took is still on
        // its way to the machine, and the proof's question travels behind it, so it is
        // given the time that takes on a busy Mac.
        #expect(await link.proves(within: .seconds(10)))
        #expect(await trouble(running: "echo", on: link, within: .seconds(10)) == nil)

        link.close()
        await server.stop()
    }

    /// After a close here the answer is never that the connection went: a program
    /// that stays is cut off after the limit, asked about or not, and was closed here.
    @Test func aProgramThatStaysAfterItsCloseIsCutOffAndWasClosedHere() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("stay", within: .seconds(2))

        #expect(server.programs == 1)

        program.close()

        // Asked before the limit ran out: no status came yet, so closed here.
        #expect(await program.ended(within: .milliseconds(100)) == .closedHere)

        // Nobody asks: the channel goes all the same.
        #expect(await eventually(within: .seconds(3)) { server.programs == 0 })
        #expect(await program.ended(within: .seconds(1)) == .closedHere)

        link.close()
        await server.stop()
    }
}
