//
//  LoginTests.swift
//  Zutto
//

import Testing
import ZuttoSSH

/// The host key and the login, against the test's own server: what is said for each
/// way it can go, and that no login is asked of a machine whose host key is not the
/// kept one.
@Suite(.timeLimit(.minutes(1)))
struct LoginTests {
    private func trouble(_ server: SSHServer, as signer: SSHSigner = .fresh()) async -> SSHTrouble? {
        do {
            let link = try await SSHConnector().link(to: server, as: signer, limits: .short)

            link.close()

            return nil
        } catch {
            return error
        }
    }

    @Test func aKnownHostKeyAndATakenKeyLogIn() async throws {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))

        #expect(await trouble(server.server(hostKey: server.hostKey, user: "me"), as: key) == nil)
        #expect(server.users.last == "me")

        await server.stop()
    }

    /// The machine's key comes back with the trouble, to be shown and kept, and no
    /// login was asked of the machine, so neither the user's name nor the key was
    /// sent to it. The login that follows is the control: that one the server sees.
    @Test func withoutAKeptHostKeyTheMachinesKeyIsHandedBackAndNoLoginWasAsked() async throws {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))

        #expect(await trouble(server.server(hostKey: nil), as: key) == .unknownHostKey(server.hostKey))
        #expect(server.users.isEmpty)

        // Kept, it is the key that logs in.
        #expect(await trouble(server.server(hostKey: server.hostKey, user: "me"), as: key) == nil)
        #expect(server.users == ["me"])

        await server.stop()
    }

    @Test func anotherHostKeyIsRefusedWithBothKeysAndNoLoginWasAsked() async throws {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))
        let kept = SSHHostKey.another()

        #expect(await trouble(server.server(hostKey: kept), as: key) == .otherHostKey(shown: server.hostKey, kept: kept))
        #expect(server.users.isEmpty)

        // The two say their kinds, by which a machine that only got a key of another
        // kind is told from one whose key changed.
        #expect(server.hostKey.kind == "ssh-ed25519")
        #expect(kept.kind == "ecdsa-sha2-nistp256")
        #expect(server.hostKey.fingerprint.hasPrefix("SHA256:"))
        #expect(server.hostKey.fingerprint.count == 50)

        await server.stop()
    }

    /// The asker is cancelled around the moment the login is done, many times over.
    /// Whenever a connection is handed out all the same, it is a whole one: it does
    /// not believe that it was closed here, which it would say of a program that runs.
    ///
    /// When the asker is cancelled is a staircase around how long a login takes
    /// now: a little later after each one that was cancelled, a little sooner after
    /// each that was handed out. So both happen whatever the machine's pace is, and
    /// most of them close to the moment the login is done.
    @Test func cancelledAroundTheLoginAConnectionIsWholeOrNotHandedOut() async throws {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))
        let target = server.server(hostKey: server.hostKey)

        // Where the staircase starts: how long one login takes here.
        let start = ContinuousClock.now

        try await SSHConnector().link(to: target, as: key, limits: .short).close()

        var wait = ContinuousClock.now - start
        var waits: [Duration] = []
        var handedOut = 0
        var cancelled = 0

        for _ in 0..<150 {
            let asking = Task { () -> Result<any SSHLink, SSHTrouble> in
                do throws(SSHTrouble) {
                    return .success(try await SSHConnector().link(to: target, as: key, limits: .short))
                } catch {
                    return .failure(error)
                }
            }

            waits.append(wait)

            try await Task.sleep(for: wait)
            asking.cancel()

            switch await asking.value {
            case .failure(let trouble):
                #expect(trouble == .cancelled)
                cancelled += 1
                wait = min(wait * 1.25, .seconds(1))

            case .success(let link):
                handedOut += 1
                wait = max(wait * 0.8, .microseconds(50))

                let program = try await link.run("stay", within: .seconds(2))

                #expect(await program.ended(within: .milliseconds(20)) == .notYet)
                link.close()
            }
        }

        let sorted = waits.sorted()

        print("timing: \(cancelled) logins cancelled and \(handedOut) handed out, cancelled after \(sorted[0]) at the least, \(sorted[sorted.count / 2]) in the middle and \(sorted[sorted.count - 1]) at the most")

        // Both happened, many times, or the test tried nothing.
        #expect(cancelled >= 10 && handedOut >= 10, "\(cancelled) cancelled, \(handedOut) handed out")
        #expect(await eventually { server.connections == 0 })

        await server.stop()
    }

    @Test func aKeyTheMachineDoesNotTakeIsALoginRefused() async throws {
        let server = try await TestServer(login: .takes([SSHSigner.fresh().publicKey]))

        #expect(await trouble(server.server(hostKey: server.hostKey)) == .loginRefused)
        #expect(await eventually { server.connections == 0 })

        await server.stop()
    }

    @Test func aLoginThatIsNeverAnsweredIsTooSlowWhenItsLimitRunsOut() async throws {
        let server = try await TestServer(login: .neverAnswers)
        let start = ContinuousClock.now

        #expect(await trouble(server.server(hostKey: server.hostKey)) == .tooSlow)
        #expect(ContinuousClock.now - start < .seconds(4))
        #expect(await eventually { server.connections == 0 })

        await server.stop()
    }

    @Test func somethingThatTakesTheConnectionAndSaysNothingIsTooSlow() async throws {
        let listener = try await TestListener(saying: "")
        let server = SSHServer(host: "127.0.0.1", port: listener.port, user: "somebody", hostKey: .another())

        #expect(await trouble(server) == .tooSlow)

        await listener.stop()
    }

    @Test func somethingThatSpeaksAnotherProtocolIsNotSSH() async throws {
        let listener = try await TestListener(saying: "SSH-1.5-an-old-server\r\n")
        let server = SSHServer(host: "127.0.0.1", port: listener.port, user: "somebody", hostKey: .another())

        #expect(await trouble(server) == .notSSH)

        await listener.stop()
    }

    /// Whether that reads as closed or as broken is the system's to say: the machine
    /// may have closed before or after it was written to.
    @Test func aMachineThatClosesAtOnceEndedTheConnection() async throws {
        let listener = try await TestListener(saying: "", closes: true)
        let server = SSHServer(host: "127.0.0.1", port: listener.port, user: "somebody", hostKey: .another())

        switch await trouble(server) {
        case .ended(.machineClosed), .ended(.broke): break
        case let other: Issue.record("it said \(String(describing: other))")
        }

        await listener.stop()
    }

    /// A key made with `ssh-keygen`, and its fingerprint as `ssh-keygen -l` prints it.
    @Test func aHostKeyLineIsReadAsKnownHostsHasIt() {
        let line = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAo1E/l88iAZDJ1JvtKzH3zOXfgtTmC3z31NtJCDi0qR"

        #expect(SSHHostKey(line: line)?.line == line)
        #expect(SSHHostKey(line: line + " a comment")?.line == line)
        #expect(SSHHostKey(line: line)?.kind == "ssh-ed25519")
        #expect(SSHHostKey(line: line)?.fingerprint == "SHA256:QsSoXWP1+0O7/ZLdSS73Ix6/5XLvevEnHWE2IqA23A8")
        #expect(SSHHostKey(line: "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQ") == nil)
        #expect(SSHHostKey(line: "") == nil)
    }
}
