//
//  SessionStarterTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Which program becomes a session and how it is asked: the command line a session is
/// started with, for the tool and for a program that is asked with a word first, the
/// name in what a program prints, and a session that is started to answer for itself
/// to the system's privacy.
@MainActor
struct SessionStarterTests {
    private static let app = SessionProgram(
        executable: "/Applications/Hangar.app/Contents/MacOS/Hangar",
        words: ["session"],
        name: "Hangar session",
        answersForItself: true
    )

    // MARK: The command line

    @Test func toolIsAskedWithTheCommandAloneAndAnswersForNobody() {
        let tool = SessionProgram.tool(at: "/usr/local/bin/hangar-session")

        #expect(tool == SessionProgram(executable: "/usr/local/bin/hangar-session", words: [], name: "hangar-session", answersForItself: false))
        #expect(tool.serveCommandLine(socket: "/t/s", ready: 5) == ["/usr/local/bin/hangar-session", "serve", "/t/s", "--ready-fd", "5"])
    }

    @Test func programThatIsAskedWithAWordHasItBeforeTheCommand() {
        #expect(Self.app.serveCommandLine(socket: "/t/s", ready: 7) == [
            "/Applications/Hangar.app/Contents/MacOS/Hangar", "session", "serve", "/t/s", "--ready-fd", "7",
        ])
    }

    /// What a session is started with is a command the program reads, with the word
    /// where the program's own name is otherwise.
    @Test func commandLineOfASessionIsOneTheProgramReads() {
        let words = Array(Self.app.serveCommandLine(socket: "/t/s", ready: 7).dropFirst())

        #expect(SessionCommand(arguments: words) == .serve(socket: "/t/s", readyDescriptor: 7))
    }

    // MARK: What a program prints

    @Test func usageNamesTheProgramThatPrintsIt() {
        #expect(SessionCommand.usage(of: "Hangar session").hasPrefix("""
            usage: Hangar session start <session>
                   Hangar session serve <session>
                   Hangar session connect <session>
                   Hangar session end <session>

            <session> is
            """))
        #expect(SessionCommand.usage(of: SessionProgram.toolName) == SessionCommand.usage)
    }

    @Test func whatWentWrongIsSaidUnderTheProgramsName() {
        let failed = SessionStarter.Outcome.failed(SessionExitStatus.noAnswer, "the session did not listen in time")

        #expect(failed.pid == nil)
        #expect(failed.output.isEmpty)
        #expect(failed.errors(saidBy: "Hangar session") == "Hangar session: the session did not listen in time\n")
        #expect(failed.errors(saidBy: "hangar-session") == "hangar-session: the session did not listen in time\n")
    }

    @Test func sessionThatListensIsPrintedAsItsProcessAndNothingElse() {
        let started = SessionStarter.Outcome.started(4321)

        #expect(started == SessionStarter.Outcome(status: SessionExitStatus.done, pid: 4321, message: "", answersForItself: false))
        #expect(SessionStarter.Outcome.started(4321, answersForItself: true).answersForItself)
        #expect(started.output == "4321\n")
        #expect(started.errors(saidBy: "hangar-session").isEmpty)
    }

    // MARK: Answering for itself

    /// A program that cannot be started is said so, with the status for what the
    /// system refused, whichever way it was to be started: asked to answer for
    /// itself, it is tried a second time without, and fails the same way. Only
    /// where a test's own process can start a session: on Linux starting one marks
    /// every descriptor of the process that starts it.
    @Test(.enabled(if: Platform.makesSessionsAnswerForThemselves), arguments: [true, false])
    func programThatIsNotThereIsNotStartedEitherWay(answersForItself: Bool) async throws {
        try await SessionSandbox.run { sandbox in
            let missing = SessionProgram(executable: "/nonexistent/Hangar", words: ["session"], name: "Hangar session", answersForItself: answersForItself)
            let outcome = await SessionStarter.start(socket: sandbox.newSocket(), program: missing)

            #expect(outcome.status == SessionExitStatus.systemFailure)
            #expect(outcome.pid == nil)
            #expect(!outcome.answersForItself)
            #expect(outcome.message.hasPrefix("the session could not be started: "))
        }
    }

    /// Has a session that this test's own process started ended afterwards, and its
    /// end asked about. It is this process's child, unlike a session that
    /// `hangar-session start` left: until its parent asks, a process that ended
    /// keeps its number, and the sandbox would wait for it to go.
    private func endAfterwards(_ pid: pid_t, in sandbox: SessionSandbox) {
        sandbox.afterwards.append {
            var status: Int32 = 0

            SystemByHand.kill(pid, SIGKILL)
            waitpid(pid, &status, 0)
        }
    }

    /// A session that is started to answer for itself is the process the system's
    /// privacy goes by, and one that is not has whoever answers for the process that
    /// had it started. Only where the system can be asked for it: macOS.
    @Test(.enabled(if: Platform.makesSessionsAnswerForThemselves))
    func sessionStartedToAnswerForItselfIsTheProcessTheSystemGoesBy() async throws {
        try await SessionSandbox.run { sandbox in
            let itself = SessionProgram(executable: sandbox.tool, words: [], name: SessionProgram.toolName, answersForItself: true)
            let own = await SessionStarter.start(socket: sandbox.newSocket(), program: itself)
            let ownPid = try #require(own.pid, "start said: \(own.message)")

            endAfterwards(ownPid, in: sandbox)

            let usual = await SessionStarter.start(socket: sandbox.newSocket(), program: .tool(at: sandbox.tool))
            let usualPid = try #require(usual.pid, "start said: \(usual.message)")

            endAfterwards(usualPid, in: sandbox)

            // What starting it says is what the system then says of it.
            #expect(own.answersForItself)
            #expect(!usual.answersForItself)
            #expect(SystemByHand.responsible(of: ownPid) == ownPid)
            #expect(SystemByHand.responsible(of: usualPid) == SystemByHand.responsible(of: getpid()))
            #expect(SystemByHand.responsible(of: usualPid) != usualPid)

            // Started either way it is a session of its own, and the child of
            // whoever started it for as long as that process stays.
            #expect(getsid(ownPid) == ownPid)
            #expect(SessionSandbox.parent(of: ownPid) == getpid())
        }
    }
}
