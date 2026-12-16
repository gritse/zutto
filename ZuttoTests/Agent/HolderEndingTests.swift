//
//  HolderEndingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The agent's holders without a daemon: what is known of a socket while a holder
/// starts, runs and ends, how one is ended, and the watch for its end. A holder here
/// is `zutto-session`'s, started by the tool, or any process a test starts.
@Suite(.serialized)
@MainActor
struct HolderEndingTests {
    @Test func systemCanBeAskedForADisclaimedStart() {
        #expect(Platform.makesSessionsAnswerForThemselves)
    }

    /// A session closed while its holder starts has the holder ended once it
    /// listens; a second start of the socket meanwhile gets the first's outcome.
    @Test func holderWhoseSessionClosedDuringItsStartIsEndedOnceItListens() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let socket = folder.url.path + "/" + UUID().uuidString
            let (gate, open) = AsyncStream.makeStream(of: Void.self)
            let holders = Holders(program: .agentInThisApp, folder: folder.url.path, log: .none) { socket, _ in
                for await _ in gate {
                    break
                }

                let started = try? await sandbox.start(on: socket)

                return started.map { .started($0.pid, disclaimed: true) } ?? .failed(SessionExitStatus.noSession, "no start")
            }

            let first = Task { await holders.start(socket: socket, shell: HolderShell(directory: nil)) }

            await waitUntil(timeout: .seconds(20)) { holders.known(at: socket) == .starting }

            let second = Task { await holders.start(socket: socket, shell: HolderShell(directory: nil)) }

            holders.end(socket: socket)
            open.yield()

            let pid = try #require(await first.value.pid)

            #expect(await second.value.pid == pid)

            await waitUntil(timeout: .seconds(30)) { !sandbox.isAlive(pid) }

            #expect(!sandbox.isAlive(pid))
        }
    }

    /// A holder that does not end when told is killed after the end time; while
    /// it is ended, a look knows it as ending.
    @Test func holderThatIgnoresTheTermSignalIsKilled() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()
        let holders = Holders(program: .agentInThisApp, folder: folder.url.path, endTime: .milliseconds(300), shellProgram: "/bin/cat", log: log.log)
        let stubborn = Process()
        let said = Pipe()

        stubborn.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        stubborn.arguments = ["-e", "$SIG{TERM} = 'IGNORE'; $| = 1; print \"ready\\n\"; sleep 60"]
        stubborn.standardOutput = said
        try stubborn.run()

        // It ignores the signal once it said so.
        _ = try said.fileHandleForReading.read(upToCount: 6)

        let pid = stubborn.processIdentifier
        let holder = HolderProcess(pid: pid, socket: folder.url.path + "/x", started: try #require(ProgramProcesses.started(pid)), executable: "/usr/bin/perl")

        holders.terminate(holder)

        #expect(holders.known(at: holder.socket) == .ending(holder))

        await waitUntil(timeout: .seconds(20)) { !stubborn.isRunning }

        #expect(!stubborn.isRunning)
        #expect(stubborn.terminationReason == .uncaughtSignal && stubborn.terminationStatus == SIGKILL)
        #expect(log.errors.contains { $0.contains("did not end in time") })
    }

    /// A holder that ended before it was watched is seen to end all the same.
    @Test func watchOfAHolderThatEndedAlreadySaysSo() async throws {
        let ended = Process()

        ended.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try ended.run()
        ended.waitUntilExit()

        var seen = false
        let holder = HolderProcess(pid: ended.processIdentifier, socket: "/tmp/x", started: 1, executable: "/usr/bin/true")
        let watch = HolderEndWatch(holder) { _ in seen = true }

        await waitUntil(timeout: .seconds(20)) { seen }

        #expect(seen)
        withExtendedLifetime(watch) {}
    }

    /// An adopted holder that ends is known as gone, and nothing else, until the
    /// system no longer lists it.
    @Test func adoptedHolderThatEndsIsKnownAsGone() async throws {
        let folder = try TemporaryFolder.short()
        let holders = Holders(program: .agentInThisApp, folder: folder.url.path, shellProgram: "/bin/cat", log: .none)

        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start(on: folder.url.path + "/" + UUID().uuidString)
            let holder = try #require(ProgramProcesses.holders(inside: folder.url.path)?.first)

            holders.adopt(holder)

            #expect(holders.known(at: started.socket) == .running(holder))

            SystemByHand.kill(started.pid, SIGKILL)

            await waitUntil(timeout: .seconds(20)) { holders.isGone(holder) }

            #expect(holders.isGone(holder))
            #expect(holders.known(at: started.socket) == nil)

            holders.forgetGone(listed: [])

            #expect(!holders.isGone(holder))
        }
    }

    /// A holder the system would not start disclaimed is said in the log.
    @Test func holderThatDoesNotAnswerForItselfIsSaidInTheLog() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()

        try await SessionSandbox.run { sandbox in
            let holders = Holders(program: .agentInThisApp, folder: folder.url.path, log: log.log) { socket, _ in
                let started = try? await sandbox.start(on: socket)

                return started.map { .started($0.pid) } ?? .failed(SessionExitStatus.noSession, "no start")
            }

            #expect(await holders.start(socket: folder.url.path + "/" + UUID().uuidString, shell: HolderShell(directory: nil)).pid != nil)
            #expect(log.errors.contains { $0.contains("does not answer for itself") })
        }
    }
}
