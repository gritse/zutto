//
//  ProgramModeTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// What Hangar's program was started to be, by its command line: only the first
/// argument decides, and anything it does not know means the app.
struct ProgramModeTests {
    private static let program = "/Applications/Hangar.app/Contents/MacOS/Hangar"

    @Test(arguments: [
        [],
        [program],
        // What the system and Xcode start the app with.
        [program, "-NSDocumentRevisionsDebugMode", "YES"],
        [program, "-ApplePersistenceIgnoreState", "YES", "-NSTreatUnknownArgumentsAsOpen", "NO"],
        [program, "-psn_0_12345"],
        // A word of a mode that is not the first argument is no mode.
        [program, "-AppleLanguages", "(en)", "session", "start", "/t/s"],
        [program, "/Users/me/project"],
        [program, "Session"],
        [program, "sessions"],
        [program, "Daemon"],
        [program, "--daemon"],
        [program, ""],
    ])
    func anythingButAModesWordFirstIsTheApp(arguments: [String]) {
        #expect(ProgramMode(arguments: arguments) == nil)
    }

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

    @Test func daemonWordAloneIsTheDaemonOfThisBuild() {
        #expect(ProgramMode(arguments: [Self.program, "daemon"]) == .daemon(socket: nil))
    }

    @Test func daemonWithASocketByItsAbsolutePathListensThere() {
        #expect(ProgramMode(arguments: [Self.program, "daemon", "--socket", "/t/hangar-tests/d"]) == .daemon(socket: "/t/hangar-tests/d"))
    }

    @Test func agentWordAsksAboutTheLaunchAgent() {
        #expect(ProgramMode(arguments: [Self.program, "agent", "status"]) == .agent(.status))
        #expect(ProgramMode(arguments: [Self.program, "agent", "unregister"]) == .agent(.unregister))
    }

    /// A mode's word with something after it that cannot be read is never the app:
    /// a mistake on a command line must not open a window.
    @Test(arguments: [
        ["daemon", "--socket"],
        ["daemon", "--socket", "relative/socket"],
        ["daemon", "--socket", "/t/d", "more"],
        ["daemon", "/t/d"],
        ["daemon", "--help"],
        ["daemon", "start"],
        ["agent"],
        // The app registers the agent itself, when a session is first asked for.
        ["agent", "register"],
        ["agent", "status", "now"],
        ["agent", "Status"],
    ])
    func modesWordWithWhatCannotBeReadOnlySaysHowItIsStarted(words: [String]) {
        #expect(ProgramMode(arguments: [Self.program] + words) == .usage)
    }
}
