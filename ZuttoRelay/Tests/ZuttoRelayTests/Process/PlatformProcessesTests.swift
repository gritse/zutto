//
//  PlatformProcessesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What `Platform` says of a process, asked of a real one this test started: that it
/// is there, what it runs and was started with, whose child it is, its group, its
/// directory and environment, how long ago it started, its first child, a program
/// whose file is gone, and its end, a zombie's too. And that asking keeps no memory.
@Suite(.serialized)
@MainActor
struct PlatformProcessesTests {
    private static func ends(_ program: ProgramByHand) async {
        program.terminate()

        await waitUntil(timeout: .seconds(20)) { !program.isRunning }
    }

    @Test func programIsSaidAsItWasStarted() async throws {
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let pid = sleeping.processIdentifier

        #expect(Platform.processes()?.contains(pid) == true)
        #expect(Platform.executable(of: pid).map(ProgramProcesses.resolved) == ProgramProcesses.resolved("/bin/sleep"))
        #expect(Platform.arguments(of: pid) == ["/bin/sleep", "60"])
        #expect(Platform.parent(of: pid) == getpid())
        #expect(Platform.groups(of: pid)?.group == pid)
        #expect(Platform.environment(of: pid)["PATH"] == ToolRun.usualEnvironment["PATH"])
        #expect(Platform.currentDirectory(of: pid).map(ProgramProcesses.resolved) == ProgramProcesses.resolved(FileManager.default.currentDirectoryPath))
        #expect(!Platform.hasEnded(pid))

        await Self.ends(sleeping)
    }

    /// One that ended and is not waited for yet (a zombie) has ended.
    @Test func processThatEndedHasEndedBeforeItIsWaitedFor() async throws {
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let pid = sleeping.processIdentifier

        kill(pid, SIGKILL)

        await waitUntil(timeout: .seconds(20)) { Platform.hasEnded(pid) }

        #expect(Platform.hasEnded(pid))

        await waitUntil(timeout: .seconds(20)) { !sleeping.isRunning }
    }

    /// How long ago a process started, and when by the wall clock, from the moment
    /// the system says it started.
    @Test func ageIsHowLongAgoTheProcessStarted() async throws {
        let before = Date()
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let started = try #require(ProgramProcesses.started(sleeping.processIdentifier))

        try await Task.sleep(for: .milliseconds(1100))

        let holder = HolderProcess(pid: sleeping.processIdentifier, socket: "/t/s", started: started, executable: "/bin/sleep")
        let age = holder.age(at: HolderProcess.now())
        let wallClock = Date(timeIntervalSince1970: Double(Platform.wallClockStart(of: started)) / 1_000_000)

        #expect(age >= .seconds(1) && age < .seconds(60))
        #expect(abs(wallClock.timeIntervalSince(before)) < 5)

        await Self.ends(sleeping)
    }

    @Test func firstChildIsTheProgramAProcessStarted() async throws {
        let shell = try ProgramByHand("/bin/sh", arguments: ["-c", "/bin/sleep 60; exit 0"])

        // A child runs the shell's program for a moment, until it has become `sleep`.
        await waitUntil(timeout: .seconds(20)) {
            Platform.firstChild(of: shell.processIdentifier).flatMap(Platform.executable(of:)).map(ProgramProcesses.resolved) == ProgramProcesses.resolved("/bin/sleep")
        }

        let child = try #require(Platform.firstChild(of: shell.processIdentifier))

        #expect(Platform.parent(of: child) == shell.processIdentifier)
        #expect(Platform.executable(of: child).map(ProgramProcesses.resolved) == ProgramProcesses.resolved("/bin/sleep"))

        kill(child, SIGKILL)

        await waitUntil(timeout: .seconds(20)) { !shell.isRunning }
    }

    /// The agent asks for the first child of every session's holder once a second. On
    /// Linux the system answers with a file for each thread, empty for one without
    /// children, and Foundation before Swift 6.4.4 lost 4 KB at each empty file it
    /// read: 80 MB here. Other tests that run meanwhile take memory too, so a part
    /// of that is let pass.
    @Test func askingForAChildThatIsNotThereKeepsNoMemory() async throws {
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let pid = sleeping.processIdentifier
        let before = try #require(SystemByHand.memoryInUse())

        for _ in 0 ..< 20_000 {
            _ = Platform.firstChild(of: pid)
        }

        let after = try #require(SystemByHand.memoryInUse())

        #expect(Platform.firstChild(of: pid) == nil)
        #expect(after - before < 40_000_000)

        await Self.ends(sleeping)
    }

    /// A program whose file was removed while it runs, as an update replaces it, is
    /// said at the path it had, where the system says it at all (Linux).
    @Test func programWhoseFileIsGoneIsSaidAtThePathItHad() async throws {
        let folder = try TemporaryFolder()
        let copy = folder.url.path + "/sleep"

        try FileManager.default.copyItem(atPath: ProgramProcesses.resolved("/bin/sleep"), toPath: copy)

        let sleeping = try ProgramByHand(copy, arguments: ["60"])

        try FileManager.default.removeItem(atPath: copy)

        #expect(Platform.executable(of: sleeping.processIdentifier) == (SystemByHand.saysTheProgramOfARemovedFile ? copy : nil))

        await Self.ends(sleeping)
    }

    /// A watch for a process whose number another process has now, as its start
    /// says, says the end at once, without a hint: the process it was made for is
    /// gone.
    @Test func watchOfAProcessWhoseNumberAnotherHasSaysTheEndAtOnce() async throws {
        let pid = getpid()
        let started = try #require(ProgramProcesses.started(pid))
        let ended = Flag()
        let watch = Platform.watchEnd(of: pid, started: started + 1, on: .main) {
            ended.raise()
        }

        await waitUntil(timeout: .seconds(20)) { ended.isRaised }

        #expect(ended.isRaised)

        watch.cancel()
    }

    /// The watch for a process's end says it once, on its queue.
    @Test func watchSaysTheEndOfAProcess() async throws {
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let pid = sleeping.processIdentifier
        let started = try #require(ProgramProcesses.started(pid))
        let ended = Flag()
        let watch = Platform.watchEnd(of: pid, started: started, on: .main) {
            ended.raise()
        }

        kill(pid, SIGKILL)
        watch.hint()

        await waitUntil(timeout: .seconds(20)) { ended.isRaised }

        #expect(ended.isRaised)

        watch.cancel()

        await waitUntil(timeout: .seconds(20)) { !sleeping.isRunning }
    }
}
