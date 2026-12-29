//
//  ProgramModeTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay

/// What Zutto Agent's program was started to be, by its command line: only the first
/// argument decides, and anything it does not know only says how it is started.
struct ProgramModeTests {
    private static let program = "/Applications/Zutto.app/Contents/Helpers/Zutto Agent.app/Contents/MacOS/Zutto Agent"

    /// The session's own code reads what follows, with the word where a program's
    /// name is, and says how it is started when that cannot be read.
    @Test(arguments: [
        ["start", "/t/s"],
        ["serve", "/t/s", "--ready-fd", "5"],
        ["connect", "name"],
        ["end", "/t/s"],
        [],
        ["list"],
    ])
    func sessionWordFirstIsASessionsProgramWhateverFollows(words: [String]) {
        let mode = ProgramMode(arguments: [Self.program, "session"] + words)

        #expect(mode == .session(arguments: ["session"] + words))
    }

    @Test func daemonWordAloneIsTheDaemonOfThisCopy() {
        #expect(ProgramMode(arguments: [Self.program, "daemon"]) == .daemon(socket: nil))
    }

    @Test func daemonWithASocketByItsAbsolutePathListensThere() {
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/zutto-tests/d"]) == .daemon(socket: "/t/zutto-tests/d"))
    }

    @Test func daemonWithASocketAndACatalogKeepsTheCatalogInThatFolder() {
        let mode = ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/zutto-tests/d", "--catalog", "/t/catalog"])

        #expect(mode == .daemon(socket: "/t/zutto-tests/d", catalog: "/t/catalog"))
    }

    /// A test hands the catalog over between two copies that say build numbers of
    /// their own.
    @Test func daemonWithACatalogCanSayAnotherBuildNumber() {
        let mode = ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/zutto-tests/d", "--catalog", "/t/catalog", "--agent", "12"])

        #expect(mode == .daemon(socket: "/t/zutto-tests/d", catalog: "/t/catalog", agent: 12))
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/d", "--catalog", "/t/c", "--agent", "x"]) == .usage)
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/d", "--catalog", "/t/c", "--agent", "-1"]) == .usage)
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/d", "--catalog", "/t/c", "--number", "3"]) == .usage)
    }

    /// A test's daemon has its holders start a program of the test's in place of the
    /// account's shell.
    @Test func daemonOfATestCanNameItsHoldersShell() {
        let words = [Self.program, "daemon", "--socket", "/t/d", "--catalog", "/t/c"]

        #expect(ProgramMode(arguments: words + ["--holder-shell", "/bin/cat"]) == .daemon(socket: "/t/d", catalog: "/t/c", holderShell: "/bin/cat"))
        #expect(ProgramMode(arguments: words + ["--agent", "2", "--holder-shell", "/bin/cat"]) == .daemon(socket: "/t/d", catalog: "/t/c", agent: 2, holderShell: "/bin/cat"))
        #expect(ProgramMode(arguments: words + ["--holder-shell", "cat"]) == .usage)
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--holder-shell", "/bin/cat"]) == .usage)
    }

    /// Through the stable link, `connect` alone reaches this copy's agent, and a test
    /// names the socket and catalog of an agent of its own.
    @Test func connectWordReachesTheAgentsSocket() {
        let link = "/Users/me/Library/Application Support/Zutto/bin/zutto-session"

        #expect(ProgramMode(arguments: [link, "connect"]) == .connect(socket: nil, catalog: nil))
        #expect(ProgramMode(arguments: [link, "connect", "--socket", "/t/agent", "--catalog", "/t/c"]) == .connect(socket: "/t/agent", catalog: "/t/c"))
    }

    @Test func attachWordWithAnAbsolutePathReachesThatSession() {
        #expect(ProgramMode(arguments: ["zutto-session", "attach", "/t/zutto/8F3A"]) == .attach(socket: "/t/zutto/8F3A"))
    }

    /// Opened from the Finder, with what the system adds, or asked what it does not
    /// know, it only says how it is started.
    @Test(arguments: [
        [],
        [program],
        [program, "-psn_0_12345"],
        [program, "-NSDocumentRevisionsDebugMode", "YES"],
        [program, "Session"],
        [program, "agent", "status"],
        [program, "daemon", "--socket"],
        [program, "daemon", "--socket", "relative/socket"],
        [program, "daemon", "--socket", "/t/d", "more"],
        [program, "daemon", "/t/d"],
        [program, "daemon", "--help"],
        [program, "daemon", "start"],
        [program, "daemon", "--catalog", "/t/c"],
        [program, "daemon", "--catalog", "/t/c", "--socket", "/t/d"],
        [program, "daemon", "--socket", "/t/d", "--catalog", "relative"],
        [program, "daemon", "--socket", "/t/d", "--catalog"],
        [program, "daemon", "--socket", "/t/d", "--socket", "/t/e"],
        [program, "connect", "--socket", "/t/agent"],
        [program, "connect", "--socket", "relative", "--catalog", "/t/c"],
        [program, "connect", "--catalog", "/t/c", "--socket", "/t/agent"],
        [program, "connect", "/t/agent"],
        [program, "attach"],
        [program, "attach", "8F3A"],
        [program, "attach", "/t/s", "/t/e"],
    ])
    func anythingElseOnlySaysHowItIsStarted(arguments: [String]) {
        #expect(ProgramMode(arguments: arguments) == .usage)
    }

    // MARK: The tool

    /// The tool, `zutto-session`, reads the agent's words, and leaves the rest,
    /// `session` too, to the session's own code, with the whole command line.
    @Test(arguments: [
        (["daemon", "--socket", "/t/d"], ProgramMode.daemon(socket: "/t/d")),
        (["daemon", "--socket", "/t/d", "--catalog", "/t/c", "--agent", "7"], .daemon(socket: "/t/d", catalog: "/t/c", agent: 7)),
        (["daemon"], .daemon(socket: nil)),
        (["daemon", "--ready-fd", "5"], .daemon(socket: nil, ready: 5)),
        (["daemon", "--ready-fd", "x"], .usage),
        (["daemon", "--ready-fd", "-1"], .usage),
        (["daemon", "--ready-fd"], .usage),
        (["daemon", "--socket", "/t/d", "--ready-fd", "5"], .usage),
        (["daemon", "--bogus"], .usage),
        (["--version"], .version),
        (["--version", "more"], .session(arguments: ["/usr/bin/zutto-session", "--version", "more"])),
        (["push"], .push),
        (["push", "more"], .session(arguments: ["/usr/bin/zutto-session", "push", "more"])),
        (["connect", "--socket", "/t/a", "--catalog", "/t/c"], .connect(socket: "/t/a", catalog: "/t/c")),
        (["connect"], .connect(socket: nil, catalog: nil)),
        (["connect", "--socket", "/t/a"], .usage),
        (["attach", "/t/s"], .attach(socket: "/t/s")),
        (["attach", "s"], .usage),
        (["connect", "name"], .session(arguments: ["/usr/bin/zutto-session", "connect", "name"])),
        (["start", "/t/s"], .session(arguments: ["/usr/bin/zutto-session", "start", "/t/s"])),
        (["serve", "/t/s", "--ready-fd", "5"], .session(arguments: ["/usr/bin/zutto-session", "serve", "/t/s", "--ready-fd", "5"])),
        (["session", "start", "/t/s"], .session(arguments: ["/usr/bin/zutto-session", "session", "start", "/t/s"])),
        ([], .session(arguments: ["/usr/bin/zutto-session"])),
    ])
    func toolReadsTheAgentsWordsAndLeavesTheRestToTheSession(words: [String], mode: ProgramMode) {
        #expect(ProgramMode(arguments: ["/usr/bin/zutto-session"] + words, reading: .tool) == mode)
    }

    /// Zutto Agent sends its messages itself, and has no such word.
    @Test func pushIsNoWordOfTheAppsAgent() {
        #expect(ProgramMode(arguments: ["Zutto Agent", "push"]) == .usage)
    }
}
