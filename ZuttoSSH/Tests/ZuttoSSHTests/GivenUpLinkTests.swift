//
//  GivenUpLinkTests.swift
//  Zutto
//

#if os(macOS)
import Foundation
import Testing
import ZuttoSSH

/// What becomes of what was typed into a connection that fell silent, once the
/// connection ended: closed in order it still arrives, as late as the silence lasts,
/// and given up (`abort()`) it does not, as far as this side can see to that.
///
/// Two silences differ. Without a network the bytes are still on this side, and a
/// connection that was given up sends none of them (`LoopbackCut`, only where the
/// tests may use the packet filter). With a machine whose server stands still, its
/// system has them already: the last question a connection asks as it is given up
/// has OpenSSH end before it hands them on. What the server had handed on before is
/// beyond this side, which one test says.
///
/// A program on the machine writes what it reads into a file, and the test notes when
/// the file has it.
@Suite(.serialized, .timeLimit(.minutes(5)))
struct GivenUpLinkTests {
    /// How a test ends the connection it doubts.
    enum Ending: String, CaseIterable {
        case inOrder = "closed in order"
        case givenUp = "given up"
    }

    private static let typed = "yes\n"

    /// How long the silence lasts after the connection ended.
    private static let silence = Duration.seconds(1)

    /// How long nothing may arrive after the silence for a test to say that nothing
    /// does, where it also sees that the system has no connection left that could
    /// send anything: several times longer than what arrives takes (see the timings
    /// the tests print).
    private static let quiet = Duration.seconds(2)

    private let key = SSHSigner.fresh()

    /// A connection with a program that keeps what it is sent, and "before" sent and
    /// arrived: the connection carries, and the program reads.
    private func typing(on sshd: SystemSSHD) async throws -> (link: any SSHLink, program: any SSHProgram, kept: URL) {
        let link = try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: key, limits: .short)
        let kept = sshd.file("typed")
        let program = try await link.run("cat -u >> \(kept.path)", within: .seconds(3))

        program.send(Array("before\n".utf8))

        guard await eventually(within: .seconds(5), { Self.text(of: kept) == "before\n" }) else {
            throw SystemSSHD.Failure(what: "what was sent first did not arrive: \(Self.text(of: kept))")
        }

        return (link, program, kept)
    }

    private static func text(of file: URL) -> String {
        (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    /// Types into the silence, has the connection fail its proof, and ends it.
    ///
    /// - Parameter afterAProof: Whether the connection is asked for a proof first.
    /// - Returns: When it was typed.
    private func typeIntoTheSilence(_ link: any SSHLink, _ program: any SSHProgram, ending: Ending, afterAProof: Bool = true) async -> ContinuousClock.Instant {
        let typedAt = ContinuousClock.now

        program.send(Array(Self.typed.utf8))
        await program.drained()

        // Whoever doubts a connection asks it for a proof first; an app that is left
        // gives up without one.
        if afterAProof {
            #expect(await link.proves(within: .milliseconds(500)) == false)
        }

        switch ending {
        case .inOrder: link.close()
        case .givenUp: link.abort()
        }

        #expect(await events(of: link) == [.ended(.closedHere)])

        return typedAt
    }

    // MARK: Without a network

    /// The network goes, something is typed, the connection does not prove itself
    /// and is given up; then the network is back. Nothing of it arrives, and this
    /// Mac's system has no connection left that could still send it.
    @Test(.enabled(if: LoopbackCut.here != nil), arguments: 1...10)
    func givenUpWithoutANetworkNothingArrivesOnceItIsBack(run: Int) async throws {
        let cut = try #require(LoopbackCut.here)
        let sshd = try SystemSSHD(authorized: [key])
        let (link, program, kept) = try await typing(on: sshd)

        try cut.drop(port: sshd.port)

        // However the test ends, the loopback carries again.
        defer {
            try? cut.carryAgain()
        }

        let typedAt = await typeIntoTheSilence(link, program, ending: .givenUp)

        #expect(try sshd.leftOfConnections() == [], "the system still has the connection")

        try await Task.sleep(for: Self.silence)
        try cut.carryAgain()

        #expect(await eventually(within: Self.quiet) { Self.text(of: kept) != "before\n" } == false)
        #expect(Self.text(of: kept) == "before\n")

        print("timing: given up without a network, run \(run): nothing arrived within \(ContinuousClock.now - typedAt) of typing")

        sshd.stop()
    }

    /// The fault a connection that is given up is spared: closed in order instead,
    /// the system keeps the connection and what was typed, and delivers it once the
    /// network is back, to a machine that was told nothing meanwhile.
    @Test(.enabled(if: LoopbackCut.here != nil), arguments: 1...3)
    func closedInOrderWithoutANetworkItArrivesOnceItIsBack(run: Int) async throws {
        let cut = try #require(LoopbackCut.here)
        let sshd = try SystemSSHD(authorized: [key])
        let (link, program, kept) = try await typing(on: sshd)

        try cut.drop(port: sshd.port)

        // However the test ends, the loopback carries again.
        defer {
            try? cut.carryAgain()
        }

        let typedAt = await typeIntoTheSilence(link, program, ending: .inOrder)
        let left = try sshd.leftOfConnections()

        #expect(left.count == 1, "the system has \(left)")

        try await Task.sleep(for: Self.silence)

        #expect(Self.text(of: kept) == "before\n")

        try cut.carryAgain()

        let backAt = ContinuousClock.now

        #expect(await eventually(within: .seconds(60)) { Self.text(of: kept) == "before\n" + Self.typed })

        print("timing: closed in order without a network, run \(run): the system kept \(left); it arrived \(ContinuousClock.now - typedAt) after typing, \(ContinuousClock.now - backAt) after the network was back")

        sshd.stop()
    }

    // MARK: A machine that stands still

    /// The machine's system took what was typed, and its server stands still: this
    /// side cannot take it back. A connection that is given up asks one last thing
    /// behind it and is reset, and OpenSSH, when it runs on, ends at that question
    /// before it hands the program what was typed. With a proof that failed before,
    /// as whoever doubts a connection asks one, and without.
    @Test(arguments: [true, false])
    func givenUpUnderAMachineThatStandsStillNothingArrivesWhenItRunsOn(afterAProof: Bool) async throws {
        for run in 1...10 {
            let sshd = try SystemSSHD(authorized: [key])
            let (link, program, kept) = try await typing(on: sshd)

            sshd.signalConnections(SIGSTOP)

            let typedAt = await typeIntoTheSilence(link, program, ending: .givenUp, afterAProof: afterAProof)

            try await Task.sleep(for: Self.silence)
            sshd.signalConnections(SIGCONT)

            // The server read everything and ended, and the program with it: nothing
            // is left on the machine that could still hand on what was typed.
            let onAt = ContinuousClock.now

            #expect(await eventually { sshd.connections.isEmpty }, "run \(run): the server's side of the connection is still there")

            let goneAfter = ContinuousClock.now - onAt

            #expect(Self.text(of: kept) == "before\n", "run \(run)")

            print("timing: given up under a machine that stood still, after a proof \(afterAProof), run \(run): nothing arrived; the server's side was gone \(goneAfter) after it ran on, \(ContinuousClock.now - typedAt) after typing")

            sshd.stop()
        }
    }

    /// The fault a connection that is given up is spared: closed in order instead,
    /// what was typed is handed to the program as soon as the machine runs on.
    @Test(arguments: 1...3)
    func closedInOrderUnderAMachineThatStandsStillItArrivesWhenItRunsOn(run: Int) async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let (link, program, kept) = try await typing(on: sshd)

        sshd.signalConnections(SIGSTOP)

        let typedAt = await typeIntoTheSilence(link, program, ending: .inOrder)

        try await Task.sleep(for: Self.silence)

        #expect(Self.text(of: kept) == "before\n")

        sshd.signalConnections(SIGCONT)

        let onAt = ContinuousClock.now

        #expect(await eventually(within: Self.quiet) { Self.text(of: kept) == "before\n" + Self.typed })

        print("timing: closed in order under a machine that stood still, run \(run): it arrived \(ContinuousClock.now - typedAt) after typing, \(ContinuousClock.now - onAt) after the machine ran on")

        sshd.stop()
    }

    /// What is left: what the machine's server had read before the connection was
    /// given up is beyond it. Here the program stands still, the server hands it what
    /// was typed, and the connection is given up; when the program runs on, it reads
    /// it. Only the session's side could refuse that.
    @Test func whatTheServerHandedOnBeforeTheConnectionWasGivenUpIsReadLater() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: key, limits: .short)
        let kept = sshd.file("typed")

        // The shell says which process it is and halts itself before it reads.
        let program = try await link.run("echo $$; kill -STOP $$; cat -u >> \(kept.path)", within: .seconds(3))
        let said = Collected(program)

        #expect(await eventually { said.text.hasSuffix("\n") })

        let shell = try #require(pid_t(said.text.trimmingCharacters(in: .whitespacesAndNewlines)))

        // However the test ends, the shell is not left halted: it then reads to the
        // end of its input, which is over, and goes.
        defer {
            kill(shell, SIGCONT)
        }

        program.send(Array(Self.typed.utf8))
        await program.drained()

        // The server answers, so the connection proves itself, and has read what was typed by then.
        #expect(await link.proves(within: .seconds(2)))

        link.abort()

        #expect(await events(of: link) == [.ended(.closedHere)])
        #expect(await eventually { sshd.connections.allSatisfy { $0 == shell } })

        try await Task.sleep(for: Self.silence)

        #expect(Self.text(of: kept) == "")

        kill(shell, SIGCONT)

        #expect(await eventually { Self.text(of: kept) == Self.typed })

        sshd.stop()
    }

    // MARK: An app that is halted

    /// Whether a test may halt its own process: `ZuttoMobile/check.sh` says so for a
    /// run of that test alone, and `Tools/test-lost-network.sh` for one of this
    /// suite alone, so that no test of another suite stands still with it.
    private static let mayHaltItself = ProcessInfo.processInfo.environment["ZUTTO_SSH_HALTS_ITSELF"] != nil

    /// An app that gives a connection up and is halted right behind that, as by the
    /// system when it was left: the reset is made all the same. With time, the app
    /// waits for the connection's end, which is told once the system has reset it;
    /// with none, `abortNow()` returns only then. Here the test halts its own
    /// process behind each, and something outside lists the system's connections
    /// while it stands still, and has it run on.
    @Test(
        .enabled(if: mayHaltItself),
        .enabled(if: SystemSSHD.listsConnections, "this macOS lists no TCP connections to a test"),
        arguments: ["waited for the end", "no time left"]
    )
    func givenUpAndHaltedRightBehindItTheResetWasMade(how: String) async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let (link, program, _) = try await typing(on: sshd)
        let listed = sshd.file("listed")
        let running = sshd.file("running-on")
        let watcher = Process()

        // It waits until this process is halted, a minute at most, lists the
        // connections, saying first whether the process was halted then, and has
        // the process run on again and again until the test says that it does, or
        // is gone: the test is never left halted, however late it halts itself.
        let watch = #"""
            n=0
            until ps -o stat= -p "$5" | grep -q T || ! kill -0 "$5" 2> /dev/null || [ $n -ge 3000 ]; do
                sleep 0.02
                n=$((n + 1))
            done
            { ps -o stat= -p "$5" | grep -q T && echo halted || echo running; "$1" "$2" "$3"; } > "$4.part"
            mv "$4.part" "$4"
            while [ ! -e "$6" ] && kill -CONT "$5" 2> /dev/null; do sleep 0.05; done
            """#

        watcher.executableURL = URL(filePath: "/bin/sh")
        watcher.arguments = ["-c", watch, "sh"] + SystemSSHD.netstat + [listed.path, "\(getpid())", running.path]
        watcher.standardInput = FileHandle.nullDevice

        // The server stands still, so that nothing ends the connection from its side.
        sshd.signalConnections(SIGSTOP)
        program.send(Array(Self.typed.utf8))
        await program.drained()

        try watcher.run()

        if how == "no time left" {
            link.abortNow()
        } else {
            link.abort()

            for await _ in link.events {}
        }

        kill(getpid(), SIGSTOP)

        // Running on: the watcher is told so, and what the system had of the
        // connection while this process stood still is read.
        FileManager.default.createFile(atPath: running.path, contents: nil)

        let isListed = await eventually { FileManager.default.fileExists(atPath: listed.path) }
        let said = (try? String(contentsOf: listed, encoding: .utf8)) ?? ""

        // The watcher ends when it sees that the test runs on, before the folder
        // with that word goes; one that listed nothing is ended.
        if isListed {
            watcher.waitUntilExit()
        } else {
            watcher.terminate()
        }

        sshd.signalConnections(SIGCONT)
        sshd.stop()

        #expect(said.hasPrefix("halted\n"), "\(how): the process was not halted when the connections were listed: \(said.prefix(40))")

        let left = try sshd.leftOfConnections(in: said)

        #expect(left == [], "\(how): the system still had \(left)")
    }

    // MARK: A login

    /// A login the machine does not answer in time is given up, and the system has
    /// no connection left that could still deliver it. Here the server takes no
    /// connection while the phone waits.
    @Test(.enabled(if: SystemSSHD.listsConnections, "this macOS lists no TCP connections to a test"))
    func aLoginThatWasGivenUpLeavesTheSystemNoConnection() async throws {
        let sshd = try SystemSSHD(authorized: [key])

        sshd.signalListener(SIGSTOP)

        do {
            let link = try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: key, limits: .short)

            link.close()
            Issue.record("a server that takes no connection logged the phone in")
        } catch {
            #expect(error == .tooSlow)
        }

        #expect(await eventually { (try? sshd.leftOfConnections()) == [] })
        #expect(try sshd.leftOfConnections() == [])

        sshd.signalListener(SIGCONT)
        sshd.stop()
    }

    // MARK: In order

    /// A connection that answers, closed in order right behind what was sent, once
    /// that has left this side: all of it arrives, also with the program still open.
    @Test(arguments: 1...10)
    func closedInOrderRightBehindWhatWasSentItArrives(run: Int) async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let (link, program, kept) = try await typing(on: sshd)
        let last = String(repeating: "the last words \(run)\n", count: 2000)

        program.send(Array(last.utf8))
        await program.drained()
        link.close()

        #expect(await events(of: link) == [.ended(.closedHere)])
        #expect(await eventually(within: .seconds(5)) { Self.text(of: kept) == "before\n" + last })

        sshd.stop()
    }
}
#endif
