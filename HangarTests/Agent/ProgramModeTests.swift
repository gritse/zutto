//
//  ProgramModeTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay

/// What Hangar Agent's program was started to be, by its command line: only the first
/// argument decides, and anything it does not know only says how it is started.
struct ProgramModeTests {
    private static let program = "/Applications/Hangar.app/Contents/Helpers/Hangar Agent.app/Contents/MacOS/Hangar Agent"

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
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/hangar-tests/d"]) == .daemon(socket: "/t/hangar-tests/d"))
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
    ])
    func anythingElseOnlySaysHowItIsStarted(arguments: [String]) {
        #expect(ProgramMode(arguments: arguments) == .usage)
    }

    /// An older Hangar was its own daemon and the program of its sessions, and the
    /// launch agent it registered may start the app's program so: the app is not
    /// opened for it.
    @Test func appTakesTheWordsOfItsFormerModesForNoLaunch() {
        #expect(HangarMain.formerModes == ["daemon", "session", "agent"])
    }
}
