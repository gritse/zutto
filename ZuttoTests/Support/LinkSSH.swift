//
//  LinkSSH.swift
//  ZuttoTests
//

import Foundation
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Stands in for `ssh` to a Mac by running, on this Mac, what `ssh` was to run there
/// behind the destination, as the Mac's shell would: the words go to `/bin/sh -c`
/// with `HOME` set to a folder of the test's, in which the test made the agent's link
/// where Zutto looks for it (`Library/Application Support/Zutto.tests/bin`). So the
/// quoting of the link's path and of a socket is the real one. `connect` is told the
/// test's daemon by its socket and catalog, which no other Zutto reaches.
///
/// ```
/// ssh … -- work-mac "$HOME/Library/Application Support/Zutto.tests/bin/zutto-session" connect
///                   └─ /bin/sh -c '"$HOME/…/zutto-session" connect --socket <agent> --catalog <folder>'
/// ```
///
/// What makes or asks about the shared connection succeeds: there is none here. A
/// test can have a command end with a status, a line on standard output and one on
/// standard error, by its word, in place of running it, and say more of what it
/// writes and how it ends (`Scripted`): a session's frames, the end once its input
/// ends or by a signal, or none that anybody hears of in time.
@MainActor
final class LinkSSH: SSHRunning {
    /// How a command ends in place of being run.
    struct Scripted {
        let status: Int32
        var printed = ""
        var said = ""

        /// What it writes to its standard output after the line, byte for byte: a
        /// session's frames, as its `hello`.
        var bytes: [UInt8] = []

        /// How it ends once it wrote all that.
        var ending = Ending.exits

        enum Ending {
            /// It exits with its status.
            case exits

            /// It exits with its status once its input ends, as an `ssh` does that
            /// this end let go of.
            case exitsWhenItsInputEnds

            /// A signal ends it, as an `ssh` that is killed.
            case killed

            /// It closes its pipes and stays for half a minute: a program whose end
            /// nobody hears of in time.
            case staysBehindClosedPipes

            /// It stays for half a minute and says nothing more, its pipes open: an
            /// `ssh` that is still there.
            case staysSilent

            /// The end of the script that plays the command.
            fileprivate var words: String {
                switch self {
                case .exits: #"exit "$3""#
                case .exitsWhenItsInputEnds: #"cat > /dev/null; exit "$3""#
                case .killed: "kill -KILL $$"
                case .staysBehindClosedPipes: "exec sleep 30 <&- >&- 2>&-"
                case .staysSilent: "exec sleep 30"
                }
            }
        }

        /// The bytes as a format `printf` writes them from, each as its octal number.
        fileprivate var format: String {
            let numbers = bytes.map { byte in
                let octal = String(byte, radix: 8)

                return "\\" + String(repeating: "0", count: 3 - octal.count) + octal
            }

            return numbers.joined()
        }
    }

    private(set) var calls: [FakeSSH.Call] = []

    /// The programs started to carry a connection, in order: a test may cut one, as
    /// a network that goes does.
    private(set) var bridged: [SessionChild] = []

    var scripted: [String: Scripted] = [:]

    /// The home folder the Mac's shell has.
    let home: String

    private let agentSocket: String
    private let catalog: String

    init(home: String, agentSocket: String, catalog: String) {
        self.home = home
        self.agentSocket = agentSocket
        self.catalog = catalog
    }

    /// Makes the agent's link of the tests' build in a home folder, to a program.
    static func link(inHome home: String, to program: String) throws {
        let folder = home + "/Library/Application Support/" + SessionBuild.tests.supportFolder

        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try StableLink.point(folder + "/bin/" + DaemonProgram.linkName, at: program)
    }

    /// The words `ssh` was to run on the Mac, behind the destination.
    private static func command(in arguments: [String]) -> [String] {
        guard let separator = arguments.firstIndex(of: "--") else {
            return []
        }

        return Array(arguments.dropFirst(separator + 2))
    }

    /// The agent's word in the words `ssh` was to run: the one after the link, or
    /// the one after the program in a Linux machine's line, which is one word.
    private static func word(in command: [String]) -> String {
        if let word = command.dropFirst().first {
            return word
        }

        let words = [DaemonProgram.connectWord, DaemonProgram.attachWord]

        return words.first { command.first?.contains("\"$p\" \($0)") == true } ?? ""
    }

    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.run(arguments))

        return ProcessRun(status: EXIT_SUCCESS, output: Data(), errors: Data())
    }

    /// Runs the words `ssh` was to run on the Mac with the Mac's shell, here, on
    /// `input`, in `stagingEnvironment`, as a command `ssh` hands the Mac's shell.
    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.runReading(arguments, input: input))

        let environment = ToolRun.usualEnvironment.merging(stagingEnvironment) { _, named in named }

        return try await ProcessRunner.result(
            of: "/bin/sh",
            arguments: ["-c", Self.command(in: arguments).joined(separator: " ")],
            environment: environment,
            input: input,
            timeout: timeout
        )
    }

    /// The Mac's temporary folder, as its shell has it in `TMPDIR`.
    var temporary: String {
        home + "/tmp"
    }

    /// What the shell of a command with an input has beside `PATH` and `LANG`: the
    /// home folder and `TMPDIR` unless a test says otherwise.
    lazy var stagingEnvironment = ["HOME": home, "TMPDIR": temporary]

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        calls.append(.bridge(arguments))

        let command = Self.command(in: arguments)
        let word = Self.word(in: command)
        let shell = SessionBridgeLauncher(executable: URL(fileURLWithPath: "/bin/sh"), environment: ToolRun.usualEnvironment.merging(["HOME": home]) { _, named in named })

        if let scripted = scripted[word] {
            let script = #"[ -n "$1" ] && printf '%s\n' "$1"; [ -n "$4" ] && printf "$4"; printf '%s\n' "$2" >&2; "# + scripted.ending.words
            let child = try shell.start(["-c", script, "sh", scripted.printed, scripted.said, String(scripted.status), scripted.format])

            bridged.append(child)

            return child
        }

        let options = word == DaemonProgram.connectWord ? [DaemonProgram.socketOption, agentSocket.shellQuoted, DaemonProgram.catalogOption, catalog.shellQuoted] : []
        // The program in the shell's place, as the shell of one command often has it:
        // what carries the connection is the program, which a test may cut.
        let child = try shell.start(["-c", "exec " + (command + options).joined(separator: " ")])

        bridged.append(child)

        return child
    }

    func spawn(_ arguments: [String]) {
        calls.append(.spawn(arguments))
    }

    /// No test has a connection that hangs here.
    func kill(_ pid: Int32) {}

    /// Ends the programs a test had stay, once it has seen what it came for.
    func endWhatStays() {
        for child in bridged where SystemByHand.isAlive(child.pid) {
            _ = SystemByHand.kill(child.pid, SIGKILL)
        }
    }

    /// What an agent answers `hello` with, as the line a link that is played prints.
    ///
    /// - Parameter number: The agent's build number, which a Linux machine's is
    ///   taken or refused by.
    static func agentHello(number: Int = LinuxAgent.least) -> String {
        let reply = CatalogReply.hello(build: nil, pid: 1, executable: "/t/Zutto Agent", order: AgentOrder(number: number, installed: 1000), catalog: "")

        return String(decoding: DaemonLine.encoded(reply).dropLast(), as: UTF8.self)
    }

    /// What a session says first, as the bytes a holder that is played writes.
    static let sessionHello = WireFrame.encoded(SessionEvent.hello(.sample).frames)
}
