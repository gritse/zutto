//
//  SessionCommandTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What `zutto-session` makes of its command line, and what it says to one it cannot
/// read. Nothing is started.
struct SessionCommandTests {
    @Test(arguments: [
        (["zutto-session", "start", "/t/s"], SessionCommand.start(socket: "/t/s")),
        (["zutto-session", "serve", "/t/s"], .serve(socket: "/t/s", readyDescriptor: nil)),
        (["zutto-session", "serve", "/t/s", "--ready-fd", "5"], .serve(socket: "/t/s", readyDescriptor: 5)),
        (["zutto-session", "serve", "/t/s", "--ready-fd", "5", "--shell"], .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell())),
        (
            ["zutto-session", "serve", "/t/s", "--ready-fd", "5", "--shell", "--shell-in", "/Users/me/a b", "--shell-program", "/bin/cat"],
            .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell(directory: "/Users/me/a b", program: "/bin/cat"))
        ),
        (["zutto-session", "serve", "/t/s", "--ready-fd", "5", "--watchable"], .serve(socket: "/t/s", readyDescriptor: 5)),
        (
            ["zutto-session", "serve", "/t/s", "--ready-fd", "5", "--watchable", "--shell", "--shell-input", "claude --resume 5d6e"],
            .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell(input: "claude --resume 5d6e"))
        ),
        (
            ["zutto-session", "serve", "/t/s", "--ready-fd", "5", "--watchable", "--shell", "--shell-integration", "/Users/me/a b/shell-integration"],
            .serve(socket: "/t/s", readyDescriptor: 5, shell: HolderShell(integration: "/Users/me/a b/shell-integration"))
        ),
        (["zutto-session", "connect", "/t/s"], .connect(socket: "/t/s")),
        (["zutto-session", "end", "/t/s"], .end(socket: "/t/s")),
        (["/Applications/Zutto.app/Contents/MacOS/zutto-session", "start", "/t/a b"], .start(socket: "/t/a b")),
    ])
    func commandIsReadFromItsWords(arguments: [String], command: SessionCommand) {
        #expect(SessionCommand(arguments: arguments) == command)
    }

    /// A session that is asked for by a name is the socket of that name in the
    /// folder of the user's sessions. From there on the command has a path, as when
    /// it was asked for by one.
    @Test(arguments: [
        (["zutto-session", "start", "a1"], SessionCommand.start(socket: "/tmp/zutto-501/a1")),
        (["zutto-session", "serve", "a1"], .serve(socket: "/tmp/zutto-501/a1", readyDescriptor: nil)),
        (["zutto-session", "serve", "a1", "--ready-fd", "5"], .serve(socket: "/tmp/zutto-501/a1", readyDescriptor: 5)),
        (["zutto-session", "connect", "socket"], .connect(socket: "/tmp/zutto-501/socket")),
        (["zutto-session", "end", "a1"], .end(socket: "/tmp/zutto-501/a1")),
        (
            ["zutto-session", "start", "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"],
            .start(socket: "/tmp/zutto-501/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")
        ),
        (["zutto-session", "start", "/t/s"], .start(socket: "/t/s")),
    ])
    func sessionAskedForByNameIsTheSocketOfThatNameInTheFolder(arguments: [String], command: SessionCommand) {
        #expect(SessionCommand(arguments: arguments, folder: "/tmp/zutto-501") == command)
    }

    /// Without a folder to look in, which is when the variable names one by a path
    /// that is not absolute, a name is no session. A path still is.
    @Test func nameIsNoSessionWithoutAFolderToLookIn() {
        #expect(SessionCommand(arguments: ["zutto-session", "start", "a1"], folder: nil) == nil)
        #expect(SessionCommand(arguments: ["zutto-session", "start", "/t/s"], folder: nil) == .start(socket: "/t/s"))
    }

    /// The program itself looks in the folder the environment names, or the usual one.
    @Test func nameIsLookedForInTheFolderOfTheUsersSessions() throws {
        let folder = try #require(SessionFolder.current())

        #expect(SessionCommand(arguments: ["zutto-session", "connect", "a1"]) == .connect(socket: folder + "/a1"))
    }

    private static let unreadable: [[String]] = [
        [],
        ["zutto-session"],
        ["zutto-session", "--help"],
        ["zutto-session", "start"],
        ["zutto-session", "serve"],
        ["zutto-session", "connect"],
        ["zutto-session", "end"],
        ["zutto-session", "end", "a session"],
        ["zutto-session", "end", "/t/s", "now"],
        ["zutto-session", "end", "/t/s", "--ready-fd", "5"],
        ["zutto-session", "list"],
        ["zutto-session", "version"],
        ["zutto-session", "start", "relative/socket"],
        ["zutto-session", "connect", "./socket"],
        ["zutto-session", "connect", ".socket"],
        ["zutto-session", "start", "a session"],
        ["zutto-session", "start", "séance"],
        ["zutto-session", "start", ""],
        ["zutto-session", "start", String(repeating: "s", count: 65)],
        ["zutto-session", "start", "/t/s", "more"],
        ["zutto-session", "connect", "/t/s", "--ready-fd", "5"],
        ["zutto-session", "serve", "/t/s", "--ready-fd"],
        ["zutto-session", "serve", "/t/s", "--ready-fd", "five"],
        ["zutto-session", "serve", "/t/s", "--ready-fd", "-1"],
        ["zutto-session", "serve", "/t/s", "--other", "5"],
        ["zutto-session", "serve", "/t/s", "--ready-fd", "5", "more"],
        ["zutto-session", "stdio"],
        ["zutto-session", "stdio", "/t/s"],
        ["zutto-session", "attach", "/t/s"],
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

        #expect(await SessionProcess.run(arguments: ["zutto-session", command, path], program: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    /// A name that makes a path too long for an address is refused the same way.
    @Test func nameWhoseSocketDoesNotFitAnAddressIsRefused() async {
        let log = LogLines()
        let name = String(repeating: "s", count: SessionFolder.maxNameLength)
        let folder = SocketByHand.path(of: SessionSocket.maxPathLength - name.utf8.count, in: "/tmp")
        let command = SessionCommand(arguments: ["zutto-session", "start", name], folder: folder)

        #expect(command?.socket.utf8.count == SessionSocket.maxPathLength + 1)
        #expect(await SessionProcess.run(arguments: ["zutto-session", "start", command?.socket ?? ""], program: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    @Test func usageNamesTheCommandsAndWhatASessionIsAskedForBy() {
        #expect(SessionCommand.usage == """
            usage: zutto-session start <session>
                   zutto-session serve <session>
                   zutto-session connect <session>
                   zutto-session end <session>

            <session> is the absolute path of the session's socket, or a name: at most
            64 letters, digits, ".", "_" and "-", with no dot at the start. A name stands
            for the socket of that name in
              \(SessionFolder.usual)
            or in the folder that ZUTTO_SESSION_FOLDER names by its absolute path.

            """)
    }
}
