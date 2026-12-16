//
//  SessionStarterTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which program becomes a session and how it is asked: the command line a session is
/// started with, for the tool and for a program that is asked with a word first, the
/// name in what a program prints, and the process a session is.
@MainActor
struct SessionStarterTests {
    private static let app = SessionProgram(
        executable: "/Applications/Zutto.app/Contents/MacOS/Zutto",
        words: ["session"],
        name: "Zutto session"
    )

    // MARK: The command line

    @Test func toolIsAskedWithTheCommandAlone() {
        let tool = SessionProgram.tool(at: "/usr/local/bin/zutto-session")

        #expect(tool == SessionProgram(executable: "/usr/local/bin/zutto-session", words: [], name: "zutto-session"))
        #expect(tool.serveCommandLine(socket: "/t/s", ready: 5) == ["/usr/local/bin/zutto-session", "serve", "/t/s", "--ready-fd", "5", "--watchable"])
    }

    /// The tool on Linux starts its sessions from the file it runs,
    /// `/proc/self/exe`, but names itself by its path on their command lines, which
    /// the system shows and `pgrep` matches.
    @Test func toolStartedFromAnotherFileIsNamedByItsPath() {
        let tool = SessionProgram.tool(at: "/proc/self/exe", firstWord: "/usr/local/bin/zutto-session")

        #expect(tool.serveCommandLine(socket: "/t/s", ready: 5) == ["/usr/local/bin/zutto-session", "serve", "/t/s", "--ready-fd", "5", "--watchable"])
        #expect(tool.executables == ["/proc/self/exe", "/usr/local/bin/zutto-session"])
        #expect(tool.processName == "zutto-session")
        #expect(SessionProgram.tool(at: "/proc/self/exe", firstWord: SessionProgram.toolName).executables == ["/proc/self/exe"])
        #expect(SessionProgram.tool(at: "/usr/local/bin/zutto-session").executables == ["/usr/local/bin/zutto-session"])
    }

    @Test func programThatIsAskedWithAWordHasItBeforeTheCommand() {
        #expect(Self.app.serveCommandLine(socket: "/t/s", ready: 7) == [
            "/Applications/Zutto.app/Contents/MacOS/Zutto", "session", "serve", "/t/s", "--ready-fd", "7", "--watchable",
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
        #expect(SessionCommand.usage(of: "Zutto session").hasPrefix("""
            usage: Zutto session start <session>
                   Zutto session serve <session>
                   Zutto session connect <session>
                   Zutto session end <session>

            <session> is
            """))
        #expect(SessionCommand.usage(of: SessionProgram.toolName) == SessionCommand.usage)
    }

    @Test func whatWentWrongIsSaidUnderTheProgramsName() {
        let failed = SessionStarter.Outcome.failed(SessionExitStatus.noAnswer, "the session did not listen in time")

        #expect(failed.pid == nil)
        #expect(failed.output.isEmpty)
        #expect(failed.errors(saidBy: "Zutto session") == "Zutto session: the session did not listen in time\n")
        #expect(failed.errors(saidBy: "zutto-session") == "zutto-session: the session did not listen in time\n")
    }

    @Test func sessionThatListensIsPrintedAsItsProcessAndNothingElse() {
        let started = SessionStarter.Outcome.started(4321)

        #expect(started == SessionStarter.Outcome(status: SessionExitStatus.done, pid: 4321, message: "", disclaimed: false))
        #expect(started.output == "4321\n")
        #expect(started.errors(saidBy: "zutto-session").isEmpty)
    }

    // MARK: The session's process

    /// A program that cannot be started is said so, with the status for what the
    /// system refused. Only where a test's own process can start a session.
    @Test(.enabled(if: SystemByHand.startingASessionLeavesDescriptorsAsTheyAre))
    func programThatIsNotThereIsNotStarted() async throws {
        try await SessionSandbox.run { sandbox in
            let missing = SessionProgram(executable: "/nonexistent/Zutto Agent", words: ["session"], name: "Zutto Agent session")
            let outcome = await SessionStarter.start(socket: sandbox.newSocket(), program: missing)

            #expect(outcome.status == SessionExitStatus.systemFailure)
            #expect(outcome.pid == nil)
            #expect(outcome.message.hasPrefix("the session could not be started: "))
        }
    }

    /// A program whose file the system refuses to start is started from the path
    /// its command line names it by. Only where a test's own process can start a
    /// session.
    @Test(.enabled(if: SystemByHand.startingASessionLeavesDescriptorsAsTheyAre))
    func programWhoseFileIsRefusedIsStartedFromItsPath() async throws {
        try await SessionSandbox.run { sandbox in
            let refused = SessionProgram.tool(at: "/nonexistent/exe", firstWord: sandbox.tool)
            let started = await SessionStarter.start(socket: sandbox.newSocket(), program: refused)
            let pid = try #require(started.pid, "start said: \(started.message)")

            endAfterwards(pid, in: sandbox)

            #expect(Platform.arguments(of: pid)?.first == sandbox.tool)
        }
    }

    /// A session `zutto-session start` started is shown under the tool's name, with
    /// its path first on its command line, whatever file it was started from: on
    /// Linux the tool starts it from `/proc/self/exe`, which the system would show
    /// as `exe`.
    @Test func sessionTheToolStartedIsShownUnderTheToolsName() async throws {
        try await SessionSandbox.run { sandbox in
            let session = try await sandbox.start()

            #expect(SystemByHand.processName(of: session.pid) == SessionProgram.toolName)
            #expect(Platform.arguments(of: session.pid)?.first.map(ProgramProcesses.resolved) == ProgramProcesses.resolved(sandbox.tool))
        }
    }

    /// Has a session that this test's own process started ended afterwards, and its
    /// end asked about. It is this process's child, unlike a session that
    /// `zutto-session start` left: until its parent asks, a process that ended
    /// keeps its number, and the sandbox would wait for it to go.
    private func endAfterwards(_ pid: pid_t, in sandbox: SessionSandbox) {
        sandbox.afterwards.append {
            var status: Int32 = 0

            SystemByHand.kill(pid, SIGKILL)
            waitpid(pid, &status, 0)
        }
    }

    /// A session is a session of its own, the child of whoever started it for as
    /// long as that process stays, and has whoever answers for that process answer
    /// for it to the system's privacy: on a Mac the daemon, which is Zutto Agent's
    /// launch agent and answers for itself.
    @Test(.enabled(if: SystemByHand.startingASessionLeavesDescriptorsAsTheyAre))
    func sessionIsTheChildOfWhoeverStartedItAndHasItsResponsibleProcess() async throws {
        try await SessionSandbox.run { sandbox in
            let started = await SessionStarter.start(socket: sandbox.newSocket(), program: .tool(at: sandbox.tool))
            let pid = try #require(started.pid, "start said: \(started.message)")

            endAfterwards(pid, in: sandbox)

            #expect(getsid(pid) == pid)
            #expect(SessionSandbox.parent(of: pid) == getpid())
            #expect(SystemByHand.responsible(of: pid) == SystemByHand.responsible(of: getpid()))
        }
    }
}
