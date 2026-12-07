//
//  SSHConnectionTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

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
            controlPath: SSHControlPath(folder: folder.url.path + "/hangar-ssh", name: "0123456789abcdef"),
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
    /// says so, and the next try does not ask: it runs a command through the
    /// connection.
    @Test func connectionInDoubtIsNotAskedAboutButTriedThrough() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)

        #expect(await whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open), .run(commands.open)])
    }

    /// A dead connection does not answer the command either: the try is cut short
    /// at its limit, and that is what ends the connection. The next try makes one anew.
    @Test func connectionInDoubtThatDoesNotAnswerIsEnded() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)
        ssh.runFailure = .timedOut

        #expect(await whenOpen() == .hostNotReached(reason: "ssh did not answer in time"))
        #expect(ssh.calls == [.run(commands.open), .run(commands.open), .spawn(commands.close)])

        ssh.runFailure = nil

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open, commands.open])
    }

    /// The doubt is about one try: a connection that answered is asked about on this
    /// Mac again the next time.
    @Test func doubtIsSettledByTheNextTry() async {
        _ = await whenOpen()

        connections.doubt(Self.playground)

        _ = await whenOpen()

        #expect(await whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open, commands.check])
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
