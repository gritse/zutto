//
//  SessionCommandTests.swift
//  HangarTests
//

import Darwin
import Testing
@testable import Hangar

/// What `hangar-session` makes of its command line, and what it says to one it cannot
/// read. Nothing is started.
struct SessionCommandTests {
    @Test(arguments: [
        (["hangar-session", "start", "/t/s"], SessionCommand.start(socket: "/t/s")),
        (["hangar-session", "serve", "/t/s"], .serve(socket: "/t/s", readyDescriptor: nil)),
        (["hangar-session", "serve", "/t/s", "--ready-fd", "5"], .serve(socket: "/t/s", readyDescriptor: 5)),
        (["hangar-session", "connect", "/t/s"], .connect(socket: "/t/s")),
        (["/Applications/Hangar.app/Contents/MacOS/hangar-session", "start", "/t/a b"], .start(socket: "/t/a b")),
        (["hangar-session", "stdio"], .stdio),
    ])
    func commandIsReadFromItsWords(arguments: [String], command: SessionCommand) {
        #expect(SessionCommand(arguments: arguments) == command)
    }

    private static let unreadable: [[String]] = [
        [],
        ["hangar-session"],
        ["hangar-session", "--help"],
        ["hangar-session", "start"],
        ["hangar-session", "serve"],
        ["hangar-session", "connect"],
        ["hangar-session", "start", "relative/socket"],
        ["hangar-session", "connect", "socket"],
        ["hangar-session", "start", "/t/s", "more"],
        ["hangar-session", "connect", "/t/s", "--ready-fd", "5"],
        ["hangar-session", "serve", "/t/s", "--ready-fd"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "five"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "-1"],
        ["hangar-session", "serve", "/t/s", "--other", "5"],
        ["hangar-session", "serve", "/t/s", "--ready-fd", "5", "more"],
        ["hangar-session", "stdio", "more"],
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

        #expect(await SessionProcess.run(arguments: arguments, executable: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    /// A socket's path that does not fit an address is refused before anything is
    /// started, whatever was asked for.
    @Test(arguments: ["start", "serve", "connect"])
    func pathThatDoesNotFitAnAddressIsRefusedBeforeAnythingIsDone(command: String) async {
        let log = LogLines()
        let path = SocketByHand.path(of: SessionSocket.maxPathLength + 1, in: "/tmp")

        #expect(await SessionProcess.run(arguments: ["hangar-session", command, path], executable: nil, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }

    @Test func usageNamesTheThreeCommands() {
        #expect(SessionCommand.usage == """
            usage: hangar-session start <socket>
                   hangar-session serve <socket>
                   hangar-session connect <socket>

            """)
    }

    // MARK: The line a session says when it listens

    @Test func readinessIsWrittenAsOneLineAndReadBack() {
        #expect(SessionReadiness.ready.line == "ready\n")
        #expect(SessionReadiness.failed("a session listens there already").line == "error: a session listens there already\n")
        #expect(SessionReadiness(line: "ready\n") == .ready)
        #expect(SessionReadiness(line: "ready") == .ready)
        #expect(SessionReadiness(line: "error: bind failed: Permission denied") == .failed("bind failed: Permission denied"))
    }

    @Test(arguments: ["", "\n", "readying", "ok", "Error: no"])
    func lineThatIsNeitherIsNotRead(line: String) {
        #expect(SessionReadiness(line: line) == nil)
    }
}
