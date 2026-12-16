//
//  HolderEndWatchTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The watch for a holder's end, on a watch the test hands in (`FakeProcessEnd`),
/// which looks by itself only once an hour: a hint has it see the end at once, the
/// end is said once, and a holder that is gone, whose number another process has or
/// that is a zombie is said to have ended without a hint. The holders hint at it when
/// a holder's watch connection ends (`.over`).
@MainActor
struct HolderEndWatchTests {
    private static let holder = HolderProcess(pid: 4242, socket: "/t/s", started: 7, executable: "/usr/local/bin/zutto-session")

    /// How many times the end was said.
    @MainActor
    private final class Ends {
        var said = 0
    }

    /// How a process the test plays ends.
    enum Ending: CaseIterable, Sendable {
        case gone
        case anotherStartWithItsNumber
        case zombie

        func happen(to pid: pid_t, in processes: FakeProcessEnd) {
            switch self {
            case .gone: processes.end(pid)
            case .anotherStartWithItsNumber: processes.start(pid, at: 8)
            case .zombie: processes.becomeZombie(pid)
            }
        }
    }

    private func watch(on processes: FakeProcessEnd, ends: Ends) -> HolderEndWatch {
        HolderEndWatch(Self.holder, watching: processes.watch(of:started:then:)) { _ in
            ends.said += 1
        }
    }

    /// Without a hint the end is not looked for in a test's time; a hint has it
    /// seen at once, and said once.
    @Test(arguments: Ending.allCases)
    func endIsSeenSoonAfterAHintAndSaidOnce(ending: Ending) async throws {
        let processes = FakeProcessEnd()
        let ends = Ends()

        processes.start(Self.holder.pid, at: Self.holder.started)

        let watch = watch(on: processes, ends: ends)

        // Its first look, at once, found it running.
        await waitUntil(timeout: .seconds(20)) { processes.looks > 0 }
        ending.happen(to: Self.holder.pid, in: processes)
        try await Task.sleep(for: .milliseconds(300))

        #expect(ends.said == 0)

        watch.hint()

        await waitUntil(timeout: .seconds(20)) { ends.said > 0 }

        watch.hint()
        try await Task.sleep(for: .milliseconds(200))

        #expect(ends.said == 1)
    }

    /// A holder that ended before it was watched is said to have ended at once.
    @Test(arguments: Ending.allCases)
    func holderThatEndedBeforeItWasWatchedIsSaidToHaveEnded(ending: Ending) async throws {
        let processes = FakeProcessEnd()
        let ends = Ends()

        processes.start(Self.holder.pid, at: Self.holder.started)
        ending.happen(to: Self.holder.pid, in: processes)

        let watch = watch(on: processes, ends: ends)

        await waitUntil(timeout: .seconds(20)) { ends.said > 0 }
        try await Task.sleep(for: .milliseconds(200))

        #expect(ends.said == 1)

        watch.cancel()
    }

    /// A cancelled watch says nothing, whatever happens after.
    @Test func cancelledWatchSaysNothing() async throws {
        let processes = FakeProcessEnd()
        let ends = Ends()

        processes.start(Self.holder.pid, at: Self.holder.started)

        let watch = watch(on: processes, ends: ends)

        watch.cancel()
        processes.end(Self.holder.pid)
        watch.hint()
        try await Task.sleep(for: .milliseconds(300))

        #expect(ends.said == 0)
    }

    /// The end of a holder's watch connection (`.over`), which the kernel ends as the
    /// holder goes, has the holders look for its end at once: it is seen and said
    /// once, and the socket's holder is known to have ended.
    @Test func endOfAHoldersWatchHasItsEndSeenAtOnce() async throws {
        let folder = try TemporaryFolder.short()
        let processes = FakeProcessEnd()
        let log = LogLines()
        // A process that runs, as the holders read its start from the system.
        let pid = getpid()
        let started = try #require(ProgramProcesses.started(pid))
        let socket = folder.url.path + "/" + UUID().uuidString

        processes.start(pid, at: started)

        let holders = Holders(
            program: .agentUnderTest,
            kinship: Holders.kinshipUnderTest,
            folder: folder.url.path,
            log: log.log,
            watchEnd: processes.watch(of:started:then:)
        ) { _, _ in
            .started(pid, disclaimed: true)
        }

        _ = await holders.start(socket: socket, shell: HolderShell(directory: nil))

        let holder = try #require(holders.holder(at: socket))

        processes.end(pid)
        holders.heard(.over, from: holder)

        await waitUntil(timeout: .seconds(20)) { holders.holder(at: socket) == nil }

        #expect(holders.holder(at: socket) == nil)

        try await Task.sleep(for: .milliseconds(200))

        #expect(log.lines.filter { $0.hasSuffix("process \(pid), ended") }.count == 1)
    }
}
