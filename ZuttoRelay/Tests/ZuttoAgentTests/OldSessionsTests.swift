//
//  OldSessionsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The sessions a Zutto before the catalog left on a Linux machine are ended once,
/// the first time an agent of their kind keeps the catalog there: only those named as
/// that model named them, directly in their folder; the mark says it was done, and a
/// look that cannot tell what runs writes none.
@MainActor
struct OldSessionsTests {
    private static let folder = "/tmp/zutto-1000"
    private static let uuid = "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"

    @Test func prefixIsTheOldModelsForTheKind() throws {
        #expect(OldSessions.prefix(of: .usual) == "zutto-")
        #expect(OldSessions.prefix(of: .debug) == "zutto-debug-")
        #expect(OldSessions.prefix(of: try #require(AgentKind(name: "t1"))) == nil)
    }

    @Test(arguments: [
        ("/tmp/zutto-1000/zutto-\(uuid)", "zutto-", true),
        ("/tmp/zutto-1000/zutto-debug-\(uuid)", "zutto-", false),
        ("/tmp/zutto-1000/zutto-debug-\(uuid)", "zutto-debug-", true),
        ("/tmp/zutto-1000/zutto-\(uuid)", "zutto-debug-", false),
        ("/tmp/zutto-1000/zutto-tests-\(uuid)", "zutto-", false),
        ("/tmp/zutto-1000/zutto-not-a-uuid", "zutto-", false),
        ("/tmp/zutto-1000/agent/zutto-\(uuid)", "zutto-", false),
        ("/tmp/zutto-1000/agent/\(uuid)", "zutto-", false),
        ("/tmp/zutto-2000/zutto-\(uuid)", "zutto-", false),
    ])
    func oldSessionIsNamedByThePrefixAndAUUIDInTheFolder(socket: String, prefix: String, isOld: Bool) {
        #expect(OldSessions.isOld(socket, in: Self.folder, prefix: prefix) == isOld)
    }

    /// Each is told to end; one still there after the end time is killed; the mark
    /// is written; the next start looks at nothing.
    @Test func oldOnesEndOnceAndTheMarkIsWritten() async throws {
        let catalog = try TemporaryFolder()
        let old = HolderProcess(pid: 101, socket: "\(Self.folder)/zutto-\(Self.uuid)", started: 1, executable: "/usr/bin/zutto-session")
        let stubborn = HolderProcess(pid: 102, socket: "\(Self.folder)/zutto-\(UUID().uuidString)", started: 1, executable: "/usr/bin/zutto-session")
        let debugs = HolderProcess(pid: 103, socket: "\(Self.folder)/zutto-debug-\(Self.uuid)", started: 1, executable: "/usr/bin/zutto-session")
        var signals: [String] = []
        var ending = OldSessions(folder: Self.folder, prefix: "zutto-", mark: catalog.url.path + "/old-sessions-ended", log: .none)

        ending.holders = { _ in [old, stubborn, debugs] }
        ending.signal = { holder, number in
            signals.append("\(holder.pid) \(number)")
        }
        ending.stillRuns = { $0 == stubborn }
        ending.endTime = .milliseconds(100)

        #expect(await ending.endOnce() == .ended(2))
        #expect(signals == ["101 \(SIGTERM)", "102 \(SIGTERM)", "102 \(SIGKILL)"])
        #expect(FileManager.default.fileExists(atPath: ending.mark))

        signals = []

        #expect(await ending.endOnce() == .endedBefore)
        #expect(signals.isEmpty)
    }

    @Test func lookThatCannotTellWritesNoMark() async throws {
        let catalog = try TemporaryFolder()
        var ending = OldSessions(folder: Self.folder, prefix: "zutto-", mark: catalog.url.path + "/old-sessions-ended", log: .none)

        ending.holders = { _ in nil }

        #expect(await ending.endOnce() == .cannotTell)
        #expect(!FileManager.default.fileExists(atPath: ending.mark))
    }

    /// A kind no Zutto of that model had ends nothing, and needs no second look.
    @Test func kindWithoutOldSessionsOnlyWritesTheMark() async throws {
        let catalog = try TemporaryFolder()
        var ending = OldSessions(folder: Self.folder, prefix: nil, mark: catalog.url.path + "/catalog/m/old-sessions-ended", log: .none)
        var listed = false

        ending.holders = { _ in
            listed = true

            return []
        }

        #expect(await ending.endOnce() == .ended(0))
        #expect(!listed)
        #expect(FileManager.default.fileExists(atPath: ending.mark))
    }

    /// Real holders, as `zutto-session start <name>` left them: only the old model's
    /// of the kind end, and their sockets go.
    @Test func plantedHoldersOfTheOldModelEnd() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let old = try await sandbox.start(named: "zutto-\(UUID().uuidString)", in: folder.url.path)
            let debugs = try await sandbox.start(named: "zutto-debug-\(UUID().uuidString)", in: folder.url.path)
            let other = try await sandbox.start(named: "other-\(UUID().uuidString)", in: folder.url.path)
            let ending = OldSessions(folder: folder.url.path, prefix: "zutto-", mark: catalog.url.path + "/old-sessions-ended", log: .none)

            #expect(await ending.endOnce() == .ended(1))
            await waitUntil { !sandbox.isAlive(old.pid) }

            #expect(!sandbox.isAlive(old.pid))
            #expect(!FileManager.default.fileExists(atPath: old.socket))
            #expect(sandbox.isAlive(debugs.pid))
            #expect(sandbox.isAlive(other.pid))
            #expect(FileManager.default.fileExists(atPath: ending.mark))
        }
    }
}
