//
//  SystemSSHDTests.swift
//  Zutto
//

#if os(macOS)
import Foundation
import Testing
import ZuttoSSH

/// The package against a real OpenSSH: the Mac's own `sshd`, started by each test with
/// a configuration of the test's (`SystemSSHD`). These show what the SSH library and
/// OpenSSH make of each other, which the library's own server cannot. A Mac alone can
/// run them: the Simulator starts no program.
@Suite(.serialized, .timeLimit(.minutes(2)))
struct SystemSSHDTests {
    private let key = SSHSigner.fresh()

    private func connect(to sshd: SystemSSHD, limits: SSHLimits = .short) async throws(SSHTrouble) -> any SSHLink {
        try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: key, limits: limits)
    }

    private func trouble(running command: String, on link: any SSHLink, within limit: Duration = .seconds(3)) async -> SSHTrouble? {
        do {
            let program = try await link.run(command, within: limit)

            program.close()

            return nil
        } catch {
            return error
        }
    }

    // MARK: The login

    @Test func aTakenKeyLogsInAndARefusedOneIsALoginRefused() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("id -un", within: .seconds(3))

        #expect(await output(of: program) == NSUserName() + "\n")

        link.close()

        do {
            let link = try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: .fresh(), limits: .short)

            link.close()
            Issue.record("a key that is not authorized logged in")
        } catch {
            #expect(error == .loginRefused)
        }

        sshd.stop()
    }

    @Test func theHostKeyIsHandedBackUnknownTakenKnownAndRefusedChanged() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let kept = SSHHostKey.another()

        for (hostKey, expected) in [
            (nil, SSHTrouble.unknownHostKey(sshd.hostKey)),
            (kept, SSHTrouble.otherHostKey(shown: sshd.hostKey, kept: kept)),
        ] {
            do {
                let link = try await SSHConnector().link(to: sshd.server(hostKey: hostKey), as: key, limits: .short)

                link.close()
                Issue.record("logged in with the host key \(String(describing: hostKey))")
            } catch {
                #expect(error == expected)
            }
        }

        // No login was asked of the server: none is in its log.
        #expect(!sshd.log.contains("Accepted"))
        #expect(!sshd.log.contains("userauth-request"))

        // The control: a login with the kept key is in the log, in those words.
        let link = try await connect(to: sshd)

        #expect(sshd.log.contains("userauth-request"))
        #expect(sshd.log.contains("Accepted publickey"))

        link.close()
        sshd.stop()
    }

    // MARK: Programs

    @Test func outputStandardErrorAndStatusArrive() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("echo out; echo err >&2; exit 7", within: .seconds(3))

        #expect(await output(of: program) == "out\n")
        #expect(await program.ended(within: .seconds(3)) == .exited(7))
        #expect(program.said == "err\n")

        link.close()
        sshd.stop()
    }

    @Test func aProgramEndedByASignalSaysWhich() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("kill -TERM $$", within: .seconds(3))

        #expect(await program.ended(within: .seconds(3)) == .signalled("TERM"))

        link.close()
        sshd.stop()
    }

    /// Two programs at once on one connection, each with its own input and output,
    /// and one that ends leaves the other alone.
    @Test func twoProgramsShareOneConnection() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let first = try await link.run("echo $SSH_CONNECTION; cat", within: .seconds(3))
        let second = try await link.run("echo $SSH_CONNECTION; cat", within: .seconds(3))
        let fromFirst = Collected(first)
        let fromSecond = Collected(second)

        first.send(Array("for the first\n".utf8))
        second.send(Array("for the second\n".utf8))

        #expect(await eventually { fromFirst.text.hasSuffix("for the first\n") })

        first.close()

        #expect(await first.ended(within: .seconds(3)) == .exited(0))

        second.send(Array("still there\n".utf8))

        #expect(await eventually { fromSecond.text.hasSuffix("for the second\nstill there\n") })

        // The same connection, as the machine sees it: both say the same ports.
        #expect(fromFirst.text.split(separator: "\n").first == fromSecond.text.split(separator: "\n").first)
        #expect(sshd.log.components(separatedBy: "Accepted publickey").count == 2)

        second.close()

        #expect(await second.ended(within: .seconds(3)) == .exited(0))

        link.close()
        sshd.stop()
    }

    /// What was sent before a close arrives, all of it, and the status says that the
    /// program read it to the end. It is not about how long a write may wait, or a
    /// closed program's channel, which is closed behind what was sent: on a Mac that
    /// was busy, five megabytes took longer than the second the short limits give
    /// each, so both have ten here.
    @Test func whatWasSentBeforeACloseArrives() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let limits = SSHLimits(connecting: .seconds(3), login: .seconds(2), write: .seconds(10), closing: .seconds(10))
        let link = try await connect(to: sshd, limits: limits)
        let file = sshd.file("received")
        let program = try await link.run("cat > \(file.path)", within: .seconds(3))
        let megabyte = [UInt8](repeating: 0x2e, count: 1 << 20)

        for _ in 0..<5 {
            program.send(megabyte)
        }

        program.close()

        #expect(await program.ended(within: .seconds(10)) == .exited(0))
        #expect((try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) == 5 << 20)

        link.close()
        sshd.stop()
    }

    /// A program that prints 40 MB and ends with 7, closed here after its output
    /// waited unread: the rest is read and dropped, so `sshd` is not left blocked on
    /// it, and the status comes.
    @Test func aProgramClosedWhileItsOutputWaitedStillSaysItsStatus() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd, limits: SSHLimits(closing: .seconds(20)))
        let program = try await link.run("dd if=/dev/zero bs=1048576 count=40 2>/dev/null; exit 7", within: .seconds(3))

        try await Task.sleep(for: .seconds(2))
        program.close()

        #expect(await program.ended(within: .seconds(15)) == .exited(7))

        link.close()
        sshd.stop()
    }

    /// A shell that ends with 3 and leaves a child holding its output for three
    /// seconds: OpenSSH says the status at once and keeps the channel open. Closed
    /// here, the answer is that status, not that it was closed here.
    @Test func aStatusOpenSSHSaidIsTheAnswerWhileAChildHoldsTheChannelOpen() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd, limits: SSHLimits(closing: .seconds(20)))
        let program = try await link.run("sleep 3 & exit 3", within: .seconds(3))

        try await Task.sleep(for: .seconds(1))

        #expect(await program.ended(within: .milliseconds(200)) == .notYet)

        program.close()

        #expect(await program.ended(within: .seconds(1)) == .exited(3))

        // Its channel was let go of at once: the child there ends by itself.
        #expect(await trouble(running: "true", on: link) == nil)

        link.close()
        sshd.stop()
    }

    // MARK: What a server's configuration does

    /// `MaxSessions`: one program more is refused as a channel, which says nothing
    /// against the connection, and the programs that run go on. With `MaxSessions 1`
    /// one runs, with 2 two.
    @Test(arguments: [1, 2])
    func oneProgramMoreThanMaxSessionsIsAChannelRefused(most: Int) async throws {
        let sshd = try SystemSSHD(options: ["MaxSessions \(most)"], authorized: [key])
        let link = try await connect(to: sshd)
        var running: [any SSHProgram] = []

        for _ in 0..<most {
            running.append(try await link.run("cat", within: .seconds(3)))
        }

        #expect(await trouble(running: "cat", on: link) == .channelRefused)
        #expect(await link.proves(within: .seconds(2)))

        // Those that run are not disturbed, and when one went there is room again.
        let echoed = Collected(running[0])

        running[0].send(Array("still here\n".utf8))

        #expect(await eventually { echoed.text == "still here\n" })

        running[0].close()

        #expect(await running[0].ended(within: .seconds(3)) == .exited(0))
        #expect(await eventuallyWorks { await trouble(running: "true", on: link) == nil })

        link.close()
        sshd.stop()
    }

    /// `ClientAliveInterval 2`: the server asks every two seconds whether the client
    /// is there, and ends a connection that did not answer twice. A connection that
    /// says nothing by itself for eight seconds is still there afterwards.
    @Test func aConnectionAnswersTheServersKeepAlive() async throws {
        let sshd = try SystemSSHD(options: ["ClientAliveInterval 2", "ClientAliveCountMax 2"], authorized: [key])
        let link = try await connect(to: sshd)

        try await Task.sleep(for: .seconds(8))

        // A server that got no answer would have ended the connection after four
        // seconds, with these words in its log. That it asked at all cannot be read
        // there: `sshd` logs no keep-alive it sends.
        #expect(!sshd.log.contains("Timeout, client not responding"))
        #expect(await link.proves(within: .seconds(2)))
        #expect(await trouble(running: "true", on: link) == nil)

        link.close()
        sshd.stop()
    }

    /// A server hardened to the `-etm` MACs alone. The package's ciphers, AES-GCM, use
    /// no MAC, and OpenSSH's own `ssh` connects; the pinned library still wants one
    /// in common (`PinnedLibrary`).
    @Test func aServerWithTheEtmMACsAlone() async throws {
        let sshd = try SystemSSHD(
            options: ["MACs hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com"],
            authorized: [key]
        )

        do {
            let link = try await connect(to: sshd)
            let program = try await link.run("echo reached", within: .seconds(3))

            #expect(await output(of: program) == "reached\n")
            #expect(!PinnedLibrary.wantsAMACInCommon, "the pinned library reaches it: PinnedLibrary says otherwise")

            link.close()
        } catch {
            #expect(error == .nothingInCommon)
            #expect(PinnedLibrary.wantsAMACInCommon, "\(error)")
        }

        sshd.stop()
    }

    // MARK: A connection that ends, and one that says nothing

    @Test func cutByTheServerItEndsAndItsProgramsSayThatTheConnectionWent() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("cat", within: .seconds(3))

        sshd.signalConnections(SIGKILL)

        let events = await events(of: link)

        guard case .ended(let end) = events.last, end != .closedHere else {
            Issue.record("the connection's events were \(events)")

            return
        }

        #expect(await program.ended(within: .seconds(3)) == .cutOff(.linkEnded(end)))
        #expect(await trouble(running: "true", on: link) == .ended(end))
        #expect(await link.proves(within: .seconds(1)) == false)

        sshd.stop()
    }

    /// Closed here, nothing of the connection is left on the machine: the processes
    /// that served it are gone, the program too.
    @Test func closedHereNothingOfItIsLeftOnTheMachine() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("cat", within: .seconds(3))

        #expect(!sshd.connections.isEmpty)

        link.close()

        #expect(await events(of: link) == [.ended(.closedHere)])
        #expect(await program.ended(within: .seconds(3)) == .closedHere)
        #expect(await eventually { sshd.connections.isEmpty })

        sshd.stop()
    }

    /// A machine that stopped answering while its connection stays: the server's
    /// processes are stopped, as a machine is that froze or whose network went
    /// without a word. Nothing ends by itself; the proof says no within its limit, a
    /// program is not started within its own, and once the machine is back both work
    /// on the same connection.
    @Test func aSilentConnectionFailsItsProofAndProvesItselfAgainWhenTheMachineIsBack() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let program = try await link.run("cat", within: .seconds(3))
        let echoed = Collected(program)

        #expect(await link.proves(within: .seconds(2)))

        sshd.signalConnections(SIGSTOP)

        let start = ContinuousClock.now

        #expect(await link.proves(within: .seconds(1)) == false)
        #expect(await trouble(running: "true", on: link, within: .seconds(1)) == .programNotStarted)
        #expect(ContinuousClock.now - start < .seconds(4))

        // What is typed meanwhile is not lost: it waits, and arrives.
        program.send(Array("typed into the silence\n".utf8))
        #expect(await program.ended(within: .milliseconds(200)) == .notYet)

        sshd.signalConnections(SIGCONT)

        #expect(await link.proves(within: .seconds(3)))
        #expect(await eventually { echoed.text == "typed into the silence\n" })
        #expect(await trouble(running: "true", on: link) == nil)

        link.close()
        sshd.stop()
    }

    /// OpenSSH answers what the proof asks, at once, and nothing of it shows on the
    /// machine as a channel or a forwarding.
    @Test func openSSHAnswersTheProofWithoutAChannel() async throws {
        let sshd = try SystemSSHD(authorized: [key])
        let link = try await connect(to: sshd)
        let start = ContinuousClock.now

        for _ in 0..<5 {
            #expect(await link.proves(within: .seconds(2)))
        }

        print("timing: five proofs against sshd took \(ContinuousClock.now - start)")

        #expect(!sshd.log.contains("server_input_channel_open"))

        // The control: a program's channel is in the log, in that word.
        #expect(await trouble(running: "true", on: link) == nil)
        #expect(sshd.log.contains("server_input_channel_open"))

        link.close()
        sshd.stop()
    }
}
#endif
