//
//  RemoteSessionLauncherTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The launcher of sessions on other machines, whole, against real sessions: `ssh` is
/// stood in for by what runs the session program on this Mac (`LocalToolSSH`), so the
/// launcher's own argument lists start, connect to and end real sessions, by name, and
/// no test runs `ssh`. Where a test needs `ssh` or the machine's shell to fail, the
/// stand-in ends that command as they would.
///
/// A session outlives the test that started it, so every test runs inside
/// `SessionSandbox.run`. A session's shell is `/bin/cat`.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct RemoteSessionLauncherTests {
    private let tab = tabID(1, 1)
    private let machine = RemoteMachine.sample(name: "Playground")
    private let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    /// What the launcher is made of in a test: the stand-in for `ssh`, the launcher,
    /// and the argument lists it makes for the machine.
    private struct Made {
        let ssh: LocalToolSSH
        let connections: SSHConnections
        let launcher: RemoteSessionLauncher
        let commands: SSHCommandLine
    }

    private func make(in sandbox: SessionSandbox, helloTimeout: Duration = .seconds(20)) -> Made {
        let ssh = LocalToolSSH(tool: sandbox.tool)
        let path = SSHControlPath(folder: folder.url.path + "/hangar-ssh", name: "0123456789abcdef")
        let commands = SSHCommandLine(controlPath: path, destination: machine.destination)
        let connections = SSHConnections(ssh: ssh) { _ in commands }

        let launcher = RemoteSessionLauncher(ssh: ssh, connections: connections, build: .tests, helloTimeout: helloTimeout) { _ in
            commands
        }

        return Made(ssh: ssh, connections: connections, launcher: launcher, commands: commands)
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// Starts a session for the tab, has it start the shell it chooses, and waits
    /// until the window knows that shell's process.
    private func launchWithShell(_ made: Made, in sandbox: SessionSandbox) async throws -> (launched: LaunchedSession, shell: pid_t) {
        let launched = made.launcher.launch(for: tab, on: machine)

        sandbox.noteRemote(launched.id)

        launched.session.resize(to: .sample)
        launched.session.start(ShellStart(terminalEnvironment: ["TERM=xterm-256color"]))

        await waitUntil(timeout: .seconds(20)) { (launched.session.processes?.shell ?? 0) > 0 }

        let shell = try #require(launched.session.processes?.shell)

        sandbox.note(shell: shell, running: "cat")

        return (launched, shell)
    }

    /// Waits for the session side's outputs to end, and says what it was lost as.
    private func loss(of session: any ShellRelaying) async -> SessionLoss? {
        let seen = SeenOutputs(session)

        await waitUntil(timeout: .seconds(20)) { seen.hasEnded }

        return session.loss
    }

    /// Waits until the session has said `hello` to the tab's client: from then on it
    /// has a window, and ends when that window lets go of it. A session that never
    /// had one waits half a minute for it before it ends by itself.
    private func hasGreeted(_ session: any ShellRelaying) async -> Bool {
        let client = session as? SessionClient

        await waitUntil(timeout: .seconds(20)) { client?.state.hasSessionHello == true }

        return client?.state.hasSessionHello == true
    }

    private func isGone(_ pid: pid_t) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(pid) }

        return !SessionSandbox.isAlive(pid)
    }

    private func sessionIsGone(_ id: SessionID) async -> Bool {
        let socket = LocalToolSSH.socket(of: id)

        await waitUntil(timeout: .seconds(20)) { !FileManager.default.fileExists(atPath: socket) }

        return !FileManager.default.fileExists(atPath: socket)
    }

    // MARK: Starting

    /// The shared connection is made first, once, then the session is started by
    /// its name, and connected to. Its shell is the one that machine chooses, and
    /// what is typed reaches it. It is not on this Mac.
    @Test func launchMakesTheConnectionStartsTheSessionByNameAndCarriesTheProtocol() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)
            let seen = SeenOutputs(launched.session)

            #expect(!launched.session.isOnThisMac)
            #expect(launched.id.build == .tests)
            #expect(SocketByHand.isSocket(at: LocalToolSSH.socket(of: launched.id)))
            #expect(made.ssh.calls == [
                .run(made.commands.open),
                .run(made.commands.start(launched.id)),
                .bridge(made.commands.connect(launched.id)),
            ])

            launched.session.write(bytes("typed over there\r")[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains("typed over there") }

            #expect(seen.printed.contains("typed over there"))
            #expect(SystemByHand.executablePath(of: shell)?.hasSuffix("/cat") == true)

            launched.session.terminate()
            launched.session.close()

            #expect(await isGone(shell))
            #expect(await sessionIsGone(launched.id))
        }
    }

    /// Two tabs on one machine ride one connection: it is made once.
    @Test func secondSessionOnAMachineRidesTheConnectionThatIsThere() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let first = made.launcher.launch(for: tab, on: machine)
            let second = made.launcher.launch(for: tabID(1, 2), on: machine)

            sandbox.noteRemote(first.id)
            sandbox.noteRemote(second.id)

            #expect(await hasGreeted(first.session))
            #expect(await hasGreeted(second.session))

            #expect(made.ssh.calls.count { $0 == .run(made.commands.open) } == 1)
            #expect(made.ssh.calls.first == .run(made.commands.open))
            #expect(made.ssh.bridged.count == 2)

            first.session.close()
            second.session.close()

            #expect(await sessionIsGone(first.id))
            #expect(await sessionIsGone(second.id))
        }
    }

    // MARK: Finding a session again

    /// The window lets go, as an app that quits, and the shell runs on. The tab
    /// finds its session by the same name, and the same shell is there.
    @Test func rejoinFindsTheSessionAndItsShellAgain() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)

            launched.session.close()

            // Another launch of the app: nothing is known of a connection.
            let relaunched = make(in: sandbox)
            let found = relaunched.launcher.rejoin(launched.id, for: tab, on: machine)

            await waitUntil(timeout: .seconds(20)) { found.processes?.shell == shell }

            #expect(found.processes?.shell == shell)
            #expect(found.loss == nil)
            #expect(!found.isOnThisMac)
            #expect(SessionSandbox.isAlive(shell))
            #expect(relaunched.ssh.calls == [
                .run(relaunched.commands.open),
                .bridge(relaunched.commands.connect(launched.id)),
            ])

            found.terminate()
            found.close()

            #expect(await isGone(shell))
        }
    }

    /// The machine answered, and no session of that name listens there: the one
    /// thing that says a session is gone. Nothing is started by the launcher: what
    /// follows is the reducer's to say.
    @Test func sessionThatIsNotOnAMachineThatAnsweredIsGone() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let gone = SessionID(build: .tests, uuid: UUID())
            let found = made.launcher.rejoin(gone, for: tab, on: machine)

            #expect(await loss(of: found) == .unreachable)
            #expect(made.ssh.calls == [.run(made.commands.open), .bridge(made.commands.connect(gone))])
        }
    }

    // MARK: A machine that is not reached

    private static let sshSaid = "ssh: connect to host 192.0.2.1 port 22: Operation timed out"
    private static let notReached = SessionLaunchError.hostNotReached(reason: sshSaid)

    /// The shared connection cannot be made: nothing is started anywhere. Nothing is
    /// ended either: ssh failed by itself, and a connection that other tabs ride,
    /// made by the person's login, is not this try's to end.
    @Test func machineThatIsNotReachedStartsNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            made.ssh.scripted["true"] = .init(status: 255, said: Self.sshSaid + "\r\n")

            let launched = made.launcher.launch(for: tab, on: machine)

            #expect(await loss(of: launched.session) == .couldNotStart(Self.notReached))
            #expect(made.ssh.calls == [.run(made.commands.open)])
            #expect(!FileManager.default.fileExists(atPath: LocalToolSSH.socket(of: launched.id)))
        }
    }

    /// A session a tab had before is not said to be gone by a machine that did not
    /// answer, and no connection to it is tried.
    @Test func machineThatIsNotReachedSaysNothingOfTheSessionsOnIt() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let saved = SessionID(build: .tests, uuid: UUID())

            made.ssh.scripted["true"] = .init(status: 255, said: Self.sshSaid)

            let found = made.launcher.rejoin(saved, for: tab, on: machine)
            let lost = await loss(of: found)

            #expect(lost == .couldNotReach(Self.notReached))
            #expect(lost?.saysTheSessionIsGone == false)
            #expect(made.ssh.calls == [.run(made.commands.open)])
        }
    }

    /// ssh fails while it runs `start`: nothing came back, so a session may listen
    /// there all the same, and is told to end. The connection it rode is in doubt:
    /// the next tab does not ask whether it is there, and has it tried through.
    @Test func sshThatFailsAtStartHasWhatMayHaveStartedEnded() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            made.ssh.scripted["start"] = .init(status: 255, said: Self.sshSaid)

            let launched = made.launcher.launch(for: tab, on: machine)

            #expect(await loss(of: launched.session) == .couldNotStart(Self.notReached))
            #expect(made.ssh.calls == [
                .run(made.commands.open),
                .run(made.commands.start(launched.id)),
                .spawn(made.commands.end(launched.id)),
            ])

            made.ssh.scripted["start"] = nil

            let next = made.launcher.launch(for: tabID(1, 2), on: machine)

            sandbox.noteRemote(next.id)

            #expect(await hasGreeted(next.session))
            #expect(made.ssh.runs.filter { $0 == made.commands.check }.isEmpty)
            #expect(made.ssh.runs.filter { $0 == made.commands.open }.count == 2)

            next.session.close()

            #expect(await sessionIsGone(next.id))
        }
    }

    /// ssh fails when it is to carry the connection of a session that was started
    /// just now: the session never spoke, so it could not be started, and is told
    /// to end, which it is.
    @Test func sshThatFailsAtConnectForANewSessionEndsThatSession() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            made.ssh.scripted["connect"] = .init(status: 255, said: Self.sshSaid)

            let launched = made.launcher.launch(for: tab, on: machine)

            sandbox.noteRemote(launched.id)

            #expect(await loss(of: launched.session) == .couldNotStart(Self.notReached))

            await waitUntil(timeout: .seconds(20)) { made.ssh.calls.contains(.spawn(made.commands.end(launched.id))) }

            #expect(made.ssh.calls.contains(.spawn(made.commands.end(launched.id))))

            await made.ssh.spawnedHaveEnded()

            #expect(await sessionIsGone(launched.id))
        }
    }

    /// ssh fails when it is to carry the connection to a session a tab had before:
    /// the session is there, is not said to be gone, and is not ended.
    @Test func sshThatFailsAtConnectForASessionFromBeforeLeavesItRunning() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)

            launched.session.close()

            let relaunched = make(in: sandbox)

            relaunched.ssh.scripted["connect"] = .init(status: 255, said: Self.sshSaid)

            let found = relaunched.launcher.rejoin(launched.id, for: tab, on: machine)

            #expect(await loss(of: found) == .couldNotReach(Self.notReached))
            #expect(relaunched.ssh.spawned.isEmpty)
            #expect(SessionSandbox.isAlive(shell))

            // Reconnecting finds it, with its shell.
            relaunched.ssh.scripted["connect"] = nil

            let again = relaunched.launcher.rejoin(launched.id, for: tab, on: machine)

            await waitUntil(timeout: .seconds(20)) { again.processes?.shell == shell }

            // ssh failed over the connection, which put it in doubt: it is tried
            // through before it is counted on again, and not merely asked about.
            #expect(again.processes?.shell == shell)
            #expect(relaunched.ssh.runs == [relaunched.commands.open, relaunched.commands.open])

            again.terminate()
            again.close()

            #expect(await isGone(shell))
        }
    }

    /// A machine that runs something else in the program's place, or a `connect`
    /// whose input ended, ends with success before the session spoke. That says
    /// nothing about the session: it is not gone, and it is not ended.
    @Test func connectThatEndsWellBeforeTheSessionSpokeLeavesTheSessionRunning() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)

            launched.session.close()

            let relaunched = make(in: sandbox)

            relaunched.ssh.scripted["connect"] = .init(status: 0, said: "")

            let found = relaunched.launcher.rejoin(launched.id, for: tab, on: machine)
            let lost = await loss(of: found)

            #expect(lost == .connectionLost)
            #expect(lost?.saysTheSessionIsGone == false)
            #expect(relaunched.ssh.spawned.isEmpty)
            #expect(SessionSandbox.isAlive(shell))

            relaunched.ssh.scripted["connect"] = nil

            let again = relaunched.launcher.rejoin(launched.id, for: tab, on: machine)

            await waitUntil(timeout: .seconds(20)) { again.processes?.shell == shell }

            again.terminate()
            again.close()

            #expect(await isGone(shell))
        }
    }

    // MARK: The program on the machine

    /// The machine's shell does not find the program, cannot run it, or the
    /// program does not know the command: said as what it is, at whichever command
    /// it shows, and never as a session that is gone.
    @Test(arguments: [
        (Int32(127), SessionLaunchError.toolMissing),
        (126, .toolNotRunnable),
        (64, .toolTooOld),
    ])
    func programThatIsMissingOrTooOldIsSaidSoWhereverItShows(status: Int32, failure: SessionLaunchError) async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            made.ssh.scripted["start"] = .init(status: status, said: "bash: line 1: hangar-session: command not found")

            let launched = made.launcher.launch(for: tab, on: machine)

            #expect(await loss(of: launched.session) == .couldNotStart(failure))
            #expect(made.ssh.spawned.isEmpty)
            #expect(made.ssh.calls == [.run(made.commands.open), .run(made.commands.start(launched.id))])

            made.ssh.scripted["connect"] = .init(status: status, said: "bash: line 1: hangar-session: command not found")

            let saved = SessionID(build: .tests, uuid: UUID())
            let found = made.launcher.rejoin(saved, for: tab, on: machine)
            let lost = await loss(of: found)

            #expect(lost == .couldNotReach(failure))
            #expect(lost?.saysTheSessionIsGone == false)
        }
    }

    /// A status of the program's own that is not success is told with the number.
    @Test func startThatFailsOnTheMachineIsToldWithItsStatus() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            made.ssh.scripted["start"] = .init(status: 69, said: "hangar-session: the socket's folder is not a folder of this user's")

            let launched = made.launcher.launch(for: tab, on: machine)

            #expect(await loss(of: launched.session)
                == .couldNotStart(.startFailed(status: 69, message: "hangar-session: the socket's folder is not a folder of this user's")))
            #expect(made.ssh.spawned.isEmpty)
        }
    }

    // MARK: A connection that goes while the two speak

    /// What carries the connection is ended, as when the network goes: the session
    /// and its shell run on, the tab has lost its connection and nothing more, and
    /// finds its session again.
    @Test func connectionThatIsCutAfterTheSessionSpokeIsLostAndTheSessionRunsOn() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)
            let carrier = try #require(made.ssh.bridged.last)

            SystemByHand.kill(carrier.pid, SIGKILL)

            let lost = await loss(of: launched.session)

            #expect(lost == .connectionLost)
            #expect(lost?.saysTheSessionIsGone == false)
            #expect(SessionSandbox.isAlive(shell))
            #expect(made.ssh.spawned.isEmpty)

            let found = made.launcher.rejoin(launched.id, for: tab, on: machine)

            await waitUntil(timeout: .seconds(20)) { found.processes?.shell == shell }

            #expect(found.processes?.shell == shell)

            found.terminate()
            found.close()

            #expect(await isGone(shell))
        }
    }

    /// A session that is told to end on its machine ends, with its shell, and its
    /// window loses it. As what, is a matter of a moment: whoever tells a session to
    /// end connects to it first, which the session takes for another window.
    @Test func sessionThatIsEndedOnItsMachineEndsWithItsShell() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let (launched, shell) = try await launchWithShell(made, in: sandbox)

            made.launcher.end(launched.id, on: machine)

            #expect(made.ssh.calls.last == .spawn(made.commands.end(launched.id)))
            #expect(await loss(of: launched.session) != nil)
            #expect(await isGone(shell))
            #expect(await sessionIsGone(launched.id))
        }
    }

    /// Something listens under the session's name, takes the connection and says
    /// nothing: over a link that may be slow that is a session that does not
    /// answer, which closing the tab does not take for one that is broken.
    @Test func sessionThatSaysNothingInTimeDoesNotAnswer() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox, helloTimeout: .milliseconds(300))
            let silent = SessionID(build: .tests, uuid: UUID())

            sandbox.noteRemote(silent)
            mkdir(LocalToolSSH.folder, 0o700)

            let listener = try SessionListener(path: LocalToolSSH.socket(of: silent))

            defer {
                listener.close()
            }

            let found = made.launcher.rejoin(silent, for: tab, on: machine)

            #expect(await loss(of: found) == .noAnswer)

            // The session may be behind a connection whose network is gone: the
            // next to need the machine has the connection tried through.
            #expect(await made.connections.whenOpen(to: machine) == nil)
            #expect(made.ssh.runs == [made.commands.open, made.commands.open])

            for descriptor in listener.acceptWaiting() {
                close(descriptor)
            }
        }
    }

    /// A connection that a tab had and that ended as a session ends, or because no
    /// session listened, puts nothing in doubt: the next tab asks on this Mac.
    @Test func sessionThatIsGoneDoesNotPutTheConnectionInDoubt() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let gone = SessionID(build: .tests, uuid: UUID())

            #expect(await loss(of: made.launcher.rejoin(gone, for: tab, on: machine)) == .unreachable)
            #expect(await made.connections.whenOpen(to: machine) == nil)
            #expect(made.ssh.runs == [made.commands.open, made.commands.check])
        }
    }

    /// What the log calls an error: what somebody has to mend, and a new tab that
    /// did not come up. A machine that went away, a connection that was lost and a
    /// session that is gone are what working on another machine brings, and are noted.
    @Test func onlyWhatThePersonHasToMendIsLoggedAsAnError() {
        let wrong: [SessionLoss] = [
            .couldNotStart(.toolMissing), .couldNotReach(.toolTooOld), .couldNotReach(.toolNotRunnable),
            .couldNotReach(.remoteFailed(command: "connect", status: 71)), .couldNotStart(.startFailed(status: 69, message: "")),
            .couldNotStart(.hostNotReached(reason: "")), .protocolError, .otherVersion,
        ]
        let ordinary: [SessionLoss] = [
            .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced,
            .couldNotReach(.hostNotReached(reason: "ssh: no route")),
        ]

        #expect(wrong.filter(RemoteSessionLauncher.isSomethingWrong) == wrong)
        #expect(ordinary.filter(RemoteSessionLauncher.isSomethingWrong) == [])
    }

    // MARK: A tab that closes meanwhile

    /// The tab closes while its session is being started: the session would wait
    /// for a window that never comes, and is told to end.
    @Test func tabThatClosesWhileItsSessionIsStartedHasThatSessionEnded() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let launched = made.launcher.launch(for: tab, on: machine)

            sandbox.noteRemote(launched.id)

            made.ssh.beforeRunning = { word in
                if word == "start" {
                    launched.session.close()
                }
            }

            await waitUntil(timeout: .seconds(20)) { made.ssh.calls.contains(.spawn(made.commands.end(launched.id))) }

            #expect(made.ssh.calls == [
                .run(made.commands.open),
                .run(made.commands.start(launched.id)),
                .spawn(made.commands.end(launched.id)),
            ])
            #expect(launched.session.loss == nil)

            await made.ssh.spawnedHaveEnded()

            #expect(await sessionIsGone(launched.id))
        }
    }

    /// The tab closes while the machine is being reached: nothing is started for it.
    @Test func tabThatClosesBeforeTheMachineIsReachedStartsNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let launched = made.launcher.launch(for: tab, on: machine)

            launched.session.close()

            await waitUntil { !made.ssh.calls.isEmpty }

            try await Task.sleep(for: .milliseconds(200))

            #expect(made.ssh.calls == [.run(made.commands.open)])
        }
    }

    // MARK: Ending, disconnecting, logging in

    /// Ending a session waits for nothing: ssh is started, and that is all. So it
    /// works while the app quits.
    @Test func endingASessionStartsSSHAndWaitsForNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let session = SessionID(build: .tests, uuid: UUID())

            made.launcher.end(session, on: machine)

            #expect(made.ssh.calls == [.spawn(made.commands.end(session))])

            await made.ssh.spawnedHaveEnded()
        }
    }

    /// Ending the shared connection is one ssh too, and the next tab has the
    /// connection made again.
    @Test func disconnectingEndsTheSharedConnectionAndTheNextTabMakesItAgain() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)
            let first = made.launcher.launch(for: tab, on: machine)

            sandbox.noteRemote(first.id)

            #expect(await hasGreeted(first.session))

            first.session.close()
            made.connections.disconnect(from: machine)

            #expect(made.ssh.calls.last == .spawn(made.commands.close))

            let second = made.launcher.launch(for: tabID(1, 2), on: machine)

            sandbox.noteRemote(second.id)

            #expect(await hasGreeted(second.session))
            #expect(made.ssh.runs.filter { $0 == made.commands.open }.count == 2)

            second.session.close()

            #expect(await sessionIsGone(first.id))
            #expect(await sessionIsGone(second.id))
        }
    }

    /// The line a person logs in with is the machine's, its folder is there for
    /// the connection they make, and nothing is run for it.
    @Test func loginLineIsTheMachinesAndRunsNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let made = make(in: sandbox)

            #expect(made.connections.loginCommand(for: machine) == made.commands.login)
            #expect(made.ssh.calls.isEmpty)
            #expect(SocketByHand.mode(of: made.commands.controlPath.folder) == S_IFDIR | 0o700)
        }
    }
}
