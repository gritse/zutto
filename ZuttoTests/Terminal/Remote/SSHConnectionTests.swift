//
//  SSHConnectionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The shared connection to a machine, as what keeps it: whoever needs the machine
/// waits for one try to connect, nothing is believed for longer than a try, a try that
/// fails ends nobody's connection, and a connection that is given up while it is being
/// made is ended the moment it is there. `ssh` is a fake that starts nothing, and the
/// socket's folder is the test's own.
///
/// The tests run one after the other, so that they do not all ask for the main actor
/// at once, where other suites count on a moment's wait.
@Suite(.serialized)
@MainActor
final class SSHConnectionTests {
    private static let playground = RemoteMachine.sample(name: "Playground")

    private let folder: TemporaryFolder
    private let ssh = FakeSSH()
    private let commands: SSHCommandLine
    private let connections: SSHConnections

    init() throws {
        folder = try TemporaryFolder()

        let commands = SSHCommandLine(
            controlPath: SSHControlPath(folder: folder.url.path + "/zutto-ssh", name: "0123456789abcdef"),
            destination: Self.playground.destination
        )

        self.commands = commands
        connections = SSHConnections(ssh: ssh) { _ in commands }
    }

    /// Holds every run of `ssh` until the test lets them go.
    @MainActor
    private final class Hold {
        private var waiting: [CheckedContinuation<Void, Never>] = []
        private var isOpen = false

        var count: Int { waiting.count }

        func wait() async {
            guard !isOpen else {
                return
            }

            await withCheckedContinuation { waiting.append($0) }
        }

        func release() {
            isOpen = true

            for continuation in waiting {
                continuation.resume()
            }

            waiting = []
        }
    }

    private func whenOpen() async -> SessionLaunchError? {
        await connections.whenOpen(to: Self.playground)
    }

    /// `ssh` answers every command with this status and this line on standard error,
    /// but for the commands a test names, which succeed.
    private func failing(with status: Int32, saying said: String, but succeeding: [[String]] = []) -> ([String]) -> ProcessRun {
        { arguments in
            let isSpared = succeeding.contains(arguments)

            return ProcessRun(status: isSpared ? 0 : status, output: Data(), errors: Data(isSpared ? "".utf8 : said.utf8))
        }
    }

    /// `ssh` answers with success, but says that no connection is there once it was
    /// told to end it.
    private func answeringLikeASocket() -> ([String]) -> ProcessRun {
        { [commands, ssh] arguments in
            let isGone = arguments == commands.check && ssh.runs.contains(commands.close)

            return ProcessRun(status: isGone ? 255 : 0, output: Data(), errors: Data())
        }
    }

    // MARK: Making the connection

    @Test func firstToAskHasTheConnectionMadeInAFolderOfThePersonsAlone() async {
        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
        #expect(SocketByHand.mode(of: commands.controlPath.folder) == S_IFDIR | 0o700)
    }

    /// A launch that brings back five tabs on a machine makes one connection.
    @Test func fiveThatAskAtOnceWaitForOneTry() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }

        let asking = (1...5).map { _ in
            Task { [connections] in await connections.whenOpen(to: Self.playground) }
        }

        await waitUntil { hold.count == 1 }

        // Everyone has asked by now, and one `ssh` runs.
        try? await Task.sleep(for: .milliseconds(50))

        #expect(ssh.calls == [.run(commands.open)])

        hold.release()

        for task in asking {
            #expect(await task.value == nil)
        }

        #expect(ssh.calls == [.run(commands.open)])
    }

    // MARK: Nothing is believed for longer than a try

    /// ssh ends a connection that was not used for ten minutes: whoever asks later
    /// has ssh say whether it is still there, which touches its socket alone.
    @Test func connectionThatWasMadeIsAskedAboutBeforeItIsCountedOnAgain() async {
        _ = await whenOpen()

        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open), .run(commands.check)])
    }

    @Test func connectionThatIsGoneByNowIsMadeAgain() async {
        _ = await whenOpen()

        ssh.answer = failing(with: 255, saying: "Control socket connect: No such file or directory", but: [commands.open])

        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open), .run(commands.check), .run(commands.open)])
    }

    /// A connection that could not be made is not asked about: there is none.
    @Test func afterATryThatFailedTheNextMakesTheConnectionWithoutAsking() async {
        ssh.answer = failing(with: 255, saying: "Host key verification failed.")

        _ = await whenOpen()

        ssh.answer = { _ in ProcessRun(status: 0, output: Data(), errors: Data()) }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open])
    }

    // MARK: A connection that is in doubt

    /// ssh still keeps a connection whose network is gone, and says that it is
    /// there: asked on this Mac, it knows no better. Whoever got no answer over it
    /// says so, and the next try does not leave it at that: it runs a command through
    /// the connection, with less time to answer than a connection has to be made.
    @Test func connectionInDoubtIsTriedThroughAndIsTheSameWhenItAnswers() async {
        _ = await whenOpen()

        let number = connections.number(of: Self.playground)

        connections.doubt(Self.playground)

        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open), .run(commands.check), .run(commands.prove)])
        #expect(ssh.timeouts == [SSHConnection.openTimeout, SSHConnection.checkTimeout, SSHConnection.proofTimeout])
        #expect(connections.number(of: Self.playground) == number)
        #expect(number != nil)
    }

    /// A dead connection does not answer the command either: the proof is cut short at
    /// its limit, the connection is ended, and the same try makes another.
    @Test func connectionInDoubtThatDoesNotAnswerIsReplacedByTheSameTry() async {
        _ = await whenOpen()

        let number = connections.number(of: Self.playground)

        connections.doubt(Self.playground)
        ssh.failure = { [commands] in $0 == commands.prove ? .timedOut : nil }
        ssh.answer = answeringLikeASocket()

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.prove, commands.close, commands.check, commands.open])
        #expect(ssh.timeouts.last == SSHConnection.openTimeout)
        #expect(connections.number(of: Self.playground) != number)
    }

    /// The connection ends in the middle of the proof, as the system gives it up: the proof
    /// makes none of its own, so it fails, and what is made after it is another one.
    @Test func connectionThatEndsWhileItIsProvenIsAnotherOneAfterwards() async {
        _ = await whenOpen()

        let number = connections.number(of: Self.playground)

        connections.doubt(Self.playground)
        ssh.answer = { [commands] arguments in
            let isProof = arguments == commands.prove

            return ProcessRun(status: isProof ? 255 : 0, output: Data(), errors: Data(isProof ? "Connection closed by UNKNOWN port 65535".utf8 : "".utf8))
        }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.prove, commands.open])
        #expect(ssh.spawns.isEmpty)
        #expect(connections.number(of: Self.playground) != number)
    }

    /// Whatever the machine says is an answer: that it takes no further session, or how
    /// the command ended there.
    @Test(arguments: [
        (Int32(255), "mux_client_request_session: session request failed: Session open refused by peer"),
        (1, "This account is for Zutto alone."),
    ])
    func machineThatAnswersTheProofWithANoIsThere(status: Int32, said: String) async {
        _ = await whenOpen()

        let number = connections.number(of: Self.playground)

        connections.doubt(Self.playground)
        ssh.answer = { [commands] in
            ProcessRun(status: $0 == commands.prove ? status : 0, output: Data(), errors: Data(said.utf8))
        }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.prove])
        #expect(connections.number(of: Self.playground) == number)
    }

    /// A connection in doubt that is not there any more is made, with the time that
    /// takes, and not proven.
    @Test func connectionInDoubtThatIsGoneIsMadeWithItsFullTime() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)
        ssh.answer = failing(with: 255, saying: "Control socket connect: No such file or directory", but: [commands.open])

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.open])
        #expect(ssh.timeouts.last == SSHConnection.openTimeout)
    }

    // MARK: A connection that is dead

    /// Nothing is proven, which would only wait: the connection is ended, seen to be
    /// gone, and only then another is made.
    @Test func deadConnectionIsEndedBeforeAnotherIsMade() async {
        _ = await whenOpen()

        let number = connections.number(of: Self.playground)
        var looks = 0

        connections.replace(Self.playground)
        ssh.answer = { [commands] arguments in
            looks += arguments == commands.check ? 1 : 0

            // Its socket is still there at the first look.
            return ProcessRun(status: arguments == commands.check && looks > 1 ? 255 : 0, output: Data(), errors: Data())
        }

        #expect(ssh.calls == [.run(commands.open)])
        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.close, commands.check, commands.check, commands.open])
        #expect(connections.number(of: Self.playground) != number)

        // Once: the new one is asked about as any other.
        ssh.answer = { _ in ProcessRun(status: 0, output: Data(), errors: Data()) }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs.last == commands.check)
    }

    /// One that does not go in its time has its socket taken away: nothing new finds
    /// it, and another is made all the same.
    @Test func deadConnectionThatStaysLosesItsSocket() async throws {
        _ = await whenOpen()

        try Data().write(to: URL(filePath: commands.controlPath.path))
        connections.replace(Self.playground)
        ssh.failure = { [commands] in $0 == commands.open ? nil : .timedOut }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.close, commands.check, commands.open])
        #expect(!FileManager.default.fileExists(atPath: commands.controlPath.path))
    }

    /// One that hangs is killed, whoever it is that listens: it cannot take the next one's
    /// socket away any more, which has the same path.
    @Test func deadConnectionThatHangsIsKilled() async throws {
        let folder = try TemporaryFolder.short()
        let path = SSHControlPath(folder: folder.url.path + "/s", name: "0")
        let commands = SSHCommandLine(controlPath: path, destination: Self.playground.destination)
        let connections = SSHConnections(ssh: ssh) { _ in commands }
        let listener = Process()

        #expect(await connections.whenOpen(to: Self.playground) == nil)

        listener.executableURL = URL(filePath: "/usr/bin/nc")
        listener.arguments = ["-lkU", path.path]
        listener.standardInput = FileHandle.nullDevice
        listener.standardOutput = FileHandle.nullDevice
        listener.standardError = FileHandle.nullDevice
        try listener.run()

        defer {
            listener.terminate()
        }

        await waitUntil(timeout: .seconds(30)) { path.keeper == listener.processIdentifier }

        #expect(path.keeper == listener.processIdentifier)

        connections.replace(Self.playground)
        ssh.failure = { $0 == commands.open ? nil : .timedOut }

        #expect(await connections.whenOpen(to: Self.playground) == nil)

        await waitUntil(timeout: .seconds(30)) { !listener.isRunning }

        #expect(!listener.isRunning)
        #expect(SocketByHand.mode(of: path.path) == nil)
        #expect(path.keeper == nil)
    }

    /// Switched off while its dead connection is made anew: no other is made for nobody.
    @Test func deadConnectionThatIsGivenUpIsNotMadeAnew() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }
        ssh.failure = { _ in Task.isCancelled ? .cancelled : nil }

        let asking = Task { [connections] in await connections.whenOpen(to: Self.playground) }

        await waitUntil { hold.count == 1 }

        connections.replace(Self.playground)
        connections.disconnect(from: Self.playground)
        hold.release()

        #expect(await asking.value != nil)
        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])
    }

    /// A try from before the sleep hangs on the dead connection or on a network that
    /// went: it is cut short and begun again, and everyone who waited for it gets what
    /// the new one comes to.
    @Test func tryUnderWayIsBegunAgainForAllWhoWaitForIt() async {
        var isHanging = true

        ssh.answer = answeringLikeASocket()
        ssh.beforeAnswering = {
            if isHanging {
                try? await Task.sleep(for: .seconds(600))
            }
        }
        ssh.failure = { _ in Task.isCancelled ? .cancelled : nil }

        let asking = (1...3).map { _ in
            Task { [connections] in await connections.whenOpen(to: Self.playground) }
        }

        await waitUntil { ssh.runs == [commands.open] }

        isHanging = false
        connections.replace(Self.playground)

        for task in asking {
            #expect(await task.value == nil)
        }

        #expect(ssh.runs == [commands.open, commands.close, commands.check, commands.open])
        #expect(connections.number(of: Self.playground) == 1)
    }

    /// What rode the dead connection says how it ended while another is being made: that
    /// is no doubt about the new one.
    @Test func doubtAboutTheConnectionThatWasReplacedIsNotAboutTheNewOne() async {
        _ = await whenOpen()

        connections.replace(Self.playground)
        ssh.answer = answeringLikeASocket()
        ssh.beforeAnswering = { [connections] in connections.doubt(Self.playground) }

        _ = await whenOpen()

        ssh.beforeAnswering = {}
        ssh.answer = { _ in ProcessRun(status: 0, output: Data(), errors: Data()) }

        #expect(await whenOpen() == nil)
        #expect(ssh.runs.suffix(2) == [commands.open, commands.check])
    }

    @Test func replacingTheConnectionOfAMachineThatWasNeverAskedForDoesNothing() async {
        connections.replace(Self.playground)

        #expect(ssh.calls.isEmpty)
        #expect(connections.number(of: Self.playground) == nil)
        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
    }

    /// The doubt is about one try: a connection that answered is asked about on this
    /// Mac again the next time.
    @Test func doubtIsSettledByTheNextTry() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)

        _ = await whenOpen()

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.prove, commands.check])
    }

    /// A try in doubt that fails by itself still ends nothing: a connection that
    /// other tabs ride is theirs.
    @Test func connectionInDoubtWhoseTryFailsByItselfIsNotEnded() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)
        ssh.answer = failing(with: 255, saying: "claude@playground: Permission denied (publickey,password).")

        #expect(await whenOpen() == .hostNotReached(reason: "claude@playground: Permission denied (publickey,password)."))
        #expect(ssh.spawns.isEmpty)
    }

    @Test func doubtAboutAMachineThatWasNeverAskedForDoesNothing() async {
        connections.doubt(Self.playground)

        #expect(ssh.calls.isEmpty)
        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
    }

    // MARK: A try that fails

    /// Everyone who waited is told why. Nothing is ended: ssh failed by itself and
    /// left nothing, and a connection that other tabs ride, as the person's login
    /// made it, is not this try's to end.
    @Test func tryThatFailsTellsEveryoneWhoWaitedAndEndsNoConnection() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }
        ssh.answer = failing(with: 255, saying: "claude@playground: Permission denied (publickey,password).\r\n")

        let asking = (1...3).map { _ in
            Task { [connections] in await connections.whenOpen(to: Self.playground) }
        }

        await waitUntil { hold.count == 1 }

        hold.release()

        for task in asking {
            #expect(await task.value == .hostNotReached(reason: "claude@playground: Permission denied (publickey,password)."))
        }

        #expect(ssh.calls == [.run(commands.open)])
        #expect(ssh.spawns.isEmpty)
    }

    /// A try that had to be cut short may have left a connection half made, which
    /// is ended.
    @Test func sshThatDoesNotComeBackInTimeIsAMachineThatWasNotReachedAndIsCleanedUpAfter() async {
        ssh.runFailure = .timedOut

        #expect(await whenOpen() == .hostNotReached(reason: "ssh did not answer in time"))
        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])
    }

    @Test func sshThatCannotBeStartedIsSaidWithTheSystemsReason() async {
        ssh.runFailure = .failed(reason: "The file “ssh” doesn’t exist.")

        #expect(await whenOpen() == .hostNotReached(reason: "The file “ssh” doesn’t exist."))
        #expect(ssh.spawns.isEmpty)
    }

    /// Whoever can put a socket into the folder is who ssh would speak to: with a
    /// folder that others can use, no ssh is run.
    @Test func folderThatOthersCanUseStartsNoSSH() async throws {
        try FileManager.default.createDirectory(
            atPath: commands.controlPath.folder,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o755]
        )

        #expect(await whenOpen() == .spawn(reason: "The folder for ssh's shared connection is not this user's alone."))
        #expect(ssh.calls.isEmpty)
    }

    // MARK: Ending the connection

    @Test func disconnectingEndsTheConnectionAtOnce() async {
        _ = await whenOpen()

        connections.disconnect(from: Self.playground)

        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])

        // The next to ask makes it anew, without asking about the one that was ended.
        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open])
    }

    /// A connection left running when the app quits is the app's own process, and
    /// keeps it in the Dock as one that still runs.
    @Test func quittingEndsEveryConnectionThisLaunchMade() async {
        _ = await whenOpen()

        connections.disconnectAll()

        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])
    }

    /// A connection still being made when the app quits is ended at once all the
    /// same: the app is gone before the try is over. The try is cut short, and `ssh`
    /// is told to end what listens on the socket, which does nothing when nothing
    /// does yet.
    @Test func quittingWhileTheConnectionIsBeingMadeEndsItAtOnce() async {
        ssh.beforeAnswering = {
            try? await Task.sleep(for: .seconds(600))
        }

        let asking = Task { [connections] in await connections.whenOpen(to: Self.playground) }

        await waitUntil { ssh.calls == [.run(commands.open)] }

        connections.disconnectAll()

        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])

        // The try was cancelled: it does not wait out its `ssh`.
        _ = await asking.value

        #expect(ssh.spawns.allSatisfy { $0 == commands.close })
    }

    /// The app quits the moment a connection was asked for, before the try did anything:
    /// no `ssh` is started that would be left behind.
    @Test func quittingRightAfterAConnectionWasAskedForStartsNone() async {
        // Asks at once, and waits for the try, which has not begun.
        let asking = Task.immediate { [connections] in await connections.whenOpen(to: Self.playground) }

        connections.disconnectAll()

        #expect(await asking.value != nil)
        #expect(ssh.runs.isEmpty)
        #expect(ssh.spawns.allSatisfy { $0 == commands.close })
    }

    @Test func quittingWithNoConnectionEndsNothing() {
        connections.disconnectAll()

        #expect(ssh.calls.isEmpty)
    }

    /// A connection nothing here made may be there all the same, from a launch
    /// before or from the person's login: it is ended too.
    @Test func disconnectingAMachineThatWasNeverAskedForEndsWhatMayBeThere() {
        connections.disconnect(from: Self.playground)

        #expect(ssh.calls == [.spawn(commands.close)])
    }

    /// The machine is switched off while its connection is still being made. There
    /// is nothing to end yet: it is ended the moment it is there, and not left for
    /// the ten minutes ssh would keep it.
    @Test func connectionGivenUpWhileItIsBeingMadeIsEndedOnceItIsThere() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }

        let asking = Task { [connections] in await connections.whenOpen(to: Self.playground) }

        await waitUntil { hold.count == 1 }

        connections.disconnect(from: Self.playground)

        #expect(ssh.calls == [.run(commands.open)])

        hold.release()

        #expect(await asking.value == nil)
        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])
    }

    /// The machine is switched off and on again while its connection is still being
    /// made: it is wanted after all, and the try that was given up does not end it.
    /// There is one gate for the socket all along, so that no second try is made on
    /// it either.
    @Test func connectionGivenUpAndAskedForAgainWhileItIsBeingMadeIsKept() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }

        let first = Task { [connections] in await connections.whenOpen(to: Self.playground) }

        await waitUntil { hold.count == 1 }

        connections.disconnect(from: Self.playground)

        let second = Task { [connections] in await connections.whenOpen(to: Self.playground) }

        // The second has asked by now, and waits for the try that is under way.
        try? await Task.sleep(for: .milliseconds(50))

        #expect(ssh.calls == [.run(commands.open)])

        hold.release()

        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(ssh.calls == [.run(commands.open)])
        #expect(ssh.spawns.isEmpty)
    }

    // MARK: Logging in

    /// The line is the machine's, its folder is there for the connection the person
    /// makes by hand, and nothing is run for it.
    @Test func loginLineIsTheMachinesAndRunsNothing() {
        #expect(connections.loginCommand(for: Self.playground) == commands.login)
        #expect(ssh.calls.isEmpty)
        #expect(SocketByHand.mode(of: commands.controlPath.folder) == S_IFDIR | 0o700)
    }

    /// After a login the connection is the person's: the next to ask finds it there.
    @Test func connectionThePersonMadeIsFoundByTheNextToAsk() async {
        _ = connections.loginCommand(for: Self.playground)

        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
    }
}
