//
//  SSHConnectionTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// The gate in front of a machine: whoever needs it waits for one try to connect, and
/// a try that failed is made again by the next to ask. `ssh` is a fake that starts
/// nothing, and the socket's folder is the test's own.
///
/// The tests run one after the other, so that they do not all ask for the main actor
/// at once, where other suites count on a moment's wait.
@Suite(.serialized)
@MainActor
final class SSHConnectionTests {
    private let folder: TemporaryFolder
    private let ssh = FakeSSH()
    private let commands: SSHCommandLine
    private let connection: SSHConnection

    init() throws {
        folder = try TemporaryFolder()

        commands = SSHCommandLine(
            controlPath: SSHControlPath(folder: folder.url.path + "/hangar-ssh", name: "0123456789abcdef"),
            destination: try RemoteDestination("playground")
        )

        connection = SSHConnection(commands: commands, ssh: ssh)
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

    private func failing(with status: Int32, saying said: String) -> ([String]) -> ProcessRun {
        { _ in ProcessRun(status: status, output: Data(), errors: Data(said.utf8)) }
    }

    @Test func firstToAskHasTheConnectionMadeInAFolderOfThePersonsAlone() async {
        #expect(await connection.whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
        #expect(SocketByHand.mode(of: commands.controlPath.folder) == S_IFDIR | 0o700)
    }

    /// A launch that brings back five tabs on a machine makes one connection.
    @Test func fiveThatAskAtOnceWaitForOneTry() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }

        let asking = (1...5).map { _ in
            Task { [connection] in await connection.whenOpen() }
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

    @Test func connectionThatIsThereIsNotMadeAgain() async {
        _ = await connection.whenOpen()

        #expect(await connection.whenOpen() == nil)
        #expect(ssh.calls == [.run(commands.open)])
    }

    /// Everyone who waited is told why, what may be left of the try is dropped, and
    /// the next to ask tries again.
    @Test func tryThatFailsTellsEveryoneWhoWaitedAndIsMadeAgainByTheNext() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }
        ssh.answer = failing(with: 255, saying: "Host key verification failed.\r\n")

        let asking = (1...3).map { _ in
            Task { [connection] in await connection.whenOpen() }
        }

        await waitUntil { hold.count == 1 }

        hold.release()

        for task in asking {
            #expect(await task.value == .hostNotReached(reason: "Host key verification failed."))
        }

        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])

        ssh.answer = { _ in ProcessRun(status: 0, output: Data(), errors: Data()) }

        #expect(await connection.whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open])
    }

    @Test func sshThatDoesNotComeBackInTimeIsAMachineThatWasNotReached() async {
        ssh.runFailure = .timedOut

        #expect(await connection.whenOpen() == .hostNotReached(reason: "ssh did not answer in time"))
        #expect(ssh.calls == [.run(commands.open), .spawn(commands.close)])
    }

    @Test func sshThatCannotBeStartedIsSaidWithTheSystemsReason() async {
        ssh.runFailure = .failed(reason: "The file “ssh” doesn’t exist.")

        #expect(await connection.whenOpen() == .hostNotReached(reason: "The file “ssh” doesn’t exist."))
    }

    /// A command that rode the connection found ssh failing: the connection is not
    /// counted on, and the next to ask has it made again.
    @Test func connectionThatIsResetIsMadeAgainByTheNextToAsk() async {
        _ = await connection.whenOpen()

        connection.reset()

        #expect(await connection.whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.open])
    }

    /// A try that is under way is not thrown away by a reset: whoever waits for it
    /// still gets its answer.
    @Test func resetWhileTheConnectionIsBeingMadeChangesNothing() async {
        let hold = Hold()

        ssh.beforeAnswering = { await hold.wait() }

        let asking = Task { [connection] in await connection.whenOpen() }

        await waitUntil { hold.count == 1 }

        connection.reset()
        hold.release()

        #expect(await asking.value == nil)
        #expect(await connection.whenOpen() == nil)
        #expect(ssh.runs == [commands.open])
    }

    /// Whoever can put a socket into the folder is who ssh would speak to: with a
    /// folder that others can use, no ssh is run.
    @Test func folderThatOthersCanUseStartsNoSSH() async throws {
        try FileManager.default.createDirectory(
            atPath: commands.controlPath.folder,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o755]
        )

        #expect(await connection.whenOpen() == .spawn(reason: "The folder for ssh's shared connection is not this user's alone."))
        #expect(ssh.calls.isEmpty)
    }
}
