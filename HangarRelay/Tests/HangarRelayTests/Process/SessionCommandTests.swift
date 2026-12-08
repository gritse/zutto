//
//  SessionCommandTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What `hangar-session` makes of its command line, and what it says to one it cannot
/// read. Nothing is started.
struct SessionCommandTests {
    @Test(arguments: [
        (["hangar-session", "start", "/t/s"], SessionCommand.start(socket: "/t/s")),
        (["hangar-session", "serve", "/t/s"], .serve(socket: "/t/s", readyDescriptor: nil)),
        (["hangar-session", "serve", "/t/s", "--ready-fd", "5"], .serve(socket: "/t/s", readyDescriptor: 5)),
        (["hangar-session", "serve", "/t/s", "--ready-fd", "5", "--shell"], .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell())),
        (
            ["hangar-session", "serve", "/t/s", "--ready-fd", "5", "--shell", "--shell-in", "/Users/me/a b", "--shell-program", "/bin/cat"],
            .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell(directory: "/Users/me/a b", program: "/bin/cat"))
        ),
        (["hangar-session", "serve", "/t/s", "--ready-fd", "5", "--watchable"], .serve(socket: "/t/s", readyDescriptor: 5)),
        (
            ["hangar-session", "serve", "/t/s", "--ready-fd", "5", "--watchable", "--shell", "--shell-input", "claude --resume 5d6e"],
            .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell(input: "claude --resume 5d6e"))
        ),
        (["hangar-session", "connect", "/t/s"], .connect(socket: "/t/s")),
        (["hangar-session", "end", "/t/s"], .end(socket: "/t/s")),
        (["/Applications/Hangar.app/Contents/MacOS/hangar-session", "start", "/t/a b"], .start(socket: "/t/a b")),
    ])
    func commandIsReadFromItsWords(arguments: [String], command: SessionCommand) {
        #expect(SessionCommand(arguments: arguments) == command)
    }

    /// A session that is asked for by a name is the socket of that name in the
    /// folder of the user's sessions. From there on the command has a path, as when
    /// it was asked for by one.
    @Test(arguments: [
        (["hangar-session", "start", "a1"], SessionCommand.start(socket: "/tmp/hangar-501/a1")),
        (["hangar-session", "serve", "a1"], .serve(socket: "/tmp/hangar-501/a1", readyDescriptor: nil)),
        (["hangar-session", "serve", "a1", "--ready-fd", "5"], .serve(socket: "/tmp/hangar-501/a1", readyDescriptor: 5)),
        (["hangar-session", "connect", "socket"], .connect(socket: "/tmp/hangar-501/socket")),
        (["hangar-session", "end", "a1"], .end(socket: "/tmp/hangar-501/a1")),
        (
            ["hangar-session", "start", "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"],
            .start(socket: "/tmp/hangar-501/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")
        ),
        (["hangar-session", "start", "/t/s"], .start(socket: "/t/s")),
    ])
    func sessionAskedForByNameIsTheSocketOfThatNameInTheFolder(arguments: [String], command: SessionCommand) {
        #expect(SessionCommand(arguments: arguments, folder: "/tmp/hangar-501") == command)
    }

    /// Without a folder to look in, which is when the variable names one by a path
    /// that is not absolute, a name is no session. A path still is.
    @Test func nameIsNoSessionWithoutAFolderToLookIn() {
        #expect(SessionCommand(arguments: ["hangar-session", "start", "a1"], folder: nil) == nil)
        #expect(SessionCommand(arguments: ["hangar-session", "start", "/t/s"], folder: nil) == .start(socket: "/t/s"))
    }

    /// The program itself looks in the folder the environment names, or the usual one.
    @Test func nameIsLookedForInTheFolderOfTheUsersSessions() throws {
        let folder = try #require(SessionFolder.current())

        #expect(SessionCommand(arguments: ["hangar-session", "connect", "a1"]) == .connect(socket: folder + "/a1"))
    }

    private static let unreadable: [[String]] = [
        [],
        ["hangar-session"],
        ["hangar-session", "--help"],
        ["hangar-session", "start"],
        ["hangar-session", "serve"],
        ["hangar-session", "connect"],
        ["hangar-session", "end"],
        ["hangar-session", "end", "a session"],
        ["hangar-session", "end", "/t/s", "now"],
        ["hangar-session", "end", "/t/s", "--ready-fd", "5"],
        ["hangar-session", "list"],
        ["hangar-session", "version"],
        ["hangar-session", "start", "relative/socket"],
        ["hangar-session", "connect", "./socket"],
        ["hangar-session", "connect", ".socket"],
        ["hangar-session", "start", "a session"],
        ["hangar-session", "start", "séance"],
        ["hangar-session", "start", ""],
        ["hangar-session", "start", String(repeating: "s", count: 65)],
        ["hangar-session", "start", "/t/s", "more"],
        ["hangar-session", "connect", "/t/s", "--ready-fd", "5"],
        ["hangar-session", "serve", "/t/s", "--ready-fd"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "five"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "-1"],
        ["hangar-session", "serve", "/t/s", "--other", "5"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "5", "more"],
        ["hangar-session", "stdio"],
        ["hangar-session", "stdio", "/t/s"],
        ["hangar-session", "attach", "/t/s"],
    ]

    @Test(arguments: unreadable)
    func anythingElseIsNoCommand(arguments: [String]) {
        #expect(SessionCommand(arguments: arguments) == nil)
    }

    /// The program says how it is started, exits with the status for that, and has
    /// done nothing by then: nothing is in its log either.
    @Test(arguments: unreadable)
    func anythingElseIsAnsweredWithTheUsage(arguments: [String]) async {
        let log = LogLines()

        #expect(await SessionProcess.run(arguments: arguments, program: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    /// A socket's path that does not fit an address is refused before anything is
    /// started, whatever was asked for.
    @Test(arguments: ["start", "serve", "connect", "end"])
    func pathThatDoesNotFitAnAddressIsRefusedBeforeAnythingIsDone(command: String) async {
        let log = LogLines()
        let path = SocketByHand.path(of: SessionSocket.maxPathLength + 1, in: "/tmp")

        #expect(await SessionProcess.run(arguments: ["hangar-session", command, path], program: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    /// A name that makes a path too long for an address is refused the same way.
    @Test func nameWhoseSocketDoesNotFitAnAddressIsRefused() async {
        let log = LogLines()
        let name = String(repeating: "s", count: SessionFolder.maxNameLength)
        let folder = SocketByHand.path(of: SessionSocket.maxPathLength - name.utf8.count, in: "/tmp")
        let command = SessionCommand(arguments: ["hangar-session", "start", name], folder: folder)

        #expect(command?.socket.utf8.count == SessionSocket.maxPathLength + 1)
        #expect(await SessionProcess.run(arguments: ["hangar-session", "start", command?.socket ?? ""], program: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    @Test func usageNamesTheCommandsAndWhatASessionIsAskedForBy() {
        #expect(SessionCommand.usage == """
            usage: hangar-session start <session>
                   hangar-session serve <session>
                   hangar-session connect <session>
                   hangar-session end <session>

            <session> is the absolute path of the session's socket, or a name: at most
            64 letters, digits, ".", "_" and "-", with no dot at the start. A name stands
            for the socket of that name in
              \(SessionFolder.usual)
            or in the folder that HANGAR_SESSION_FOLDER names by its absolute path.

            """)
    }
}
