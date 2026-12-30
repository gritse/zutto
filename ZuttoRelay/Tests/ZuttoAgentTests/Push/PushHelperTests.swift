//
//  PushHelperTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The program that sends a message for the agent: played by scripts that crash, hang or say
/// nonsense, and the real one, against a server the test plays.
@MainActor
struct PushHelperTests {
    /// A helper that is this script.
    private static func helper(_ script: String, in folder: TemporaryFolder, limit: Duration = .seconds(30)) throws -> PushHelper {
        let path = folder.url.path + "/helper"

        try ("#!/bin/sh\n" + script + "\n").write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        return PushHelper(executable: path, environment: ["PATH": "/usr/bin:/bin"], limit: limit)
    }

    private static func later(_ why: String) -> PushAnswer {
        .later(after: nil, why: why)
    }

    // MARK: A program that is played

    @Test(arguments: [PushAnswer.taken, .unknownAddress, .removed, .refused("invalid"), .later(after: 7, why: "429 too_many"), .noCertificates])
    func answerIsWhatTheProgramPrints(answer: PushAnswer) async throws {
        let folder = try TemporaryFolder()
        let printed = String(decoding: try JSONEncoder().encode(answer), as: UTF8.self)

        #expect(try await Self.helper("printf '%s' '\(printed)'", in: folder).send(.sample()) == answer)
    }

    /// The address is on no command line, where every user of the machine reads it, and in
    /// no variable.
    @Test func messageIsHandedOverOnTheInputAlone() async throws {
        let folder = try TemporaryFolder()
        let script = """
            read -r line
            printf '%s' "$line" > '\(folder.url.path)/read'
            printf '%s ' "$@" > '\(folder.url.path)/words'
            env > '\(folder.url.path)/variables'
            printf '{"taken":{}}'
            """
        let message = PushMessage.sample()

        #expect(try await Self.helper(script, in: folder).send(message) == .taken)

        let read = try Data(contentsOf: folder.url.appending(path: "read"))

        #expect(try JSONDecoder().decode(PushMessage.self, from: read) == message)
        #expect(try String(contentsOf: folder.url.appending(path: "words"), encoding: .utf8) == "push ")
        #expect(try !String(contentsOf: folder.url.appending(path: "variables"), encoding: .utf8).contains(PushMessage.sampleAddress))
    }

    @Test(arguments: [
        ("kill -9 $$", "the helper ended without an answer"),
        ("kill -ABRT $$", "the helper ended without an answer"),
        ("exit 0", "the helper ended without an answer"),
        ("exit 1", "the helper ended without an answer"),
        ("echo 'Object 0x1 of class _MultiHandle deallocated'", "the helper's answer cannot be read"),
        ("printf '{\"taken\":{}}{'", "the helper's answer cannot be read"),
        ("printf '{\"gone\":{}}'", "the helper's answer cannot be read"),
        ("printf '{\"later\":{\"after\":\"x\"}}'", "the helper's answer cannot be read"),
        ("cat /dev/zero", "the helper gave no answer in time"),
    ])
    func programThatGoesWrongIsWorthAnotherTry(script: String, why: String) async throws {
        let folder = try TemporaryFolder()

        #expect(try await Self.helper(script, in: folder).send(.sample()) == Self.later(why))
    }

    /// It is killed when its time is over, with what it started.
    @Test func programThatHangsIsKilled() async throws {
        let folder = try TemporaryFolder()
        let script = """
            echo $$ > '\(folder.url.path)/pid'
            sleep 600 &
            echo $! > '\(folder.url.path)/child'
            wait
            """

        #expect(try await Self.helper(script, in: folder, limit: .seconds(2)).send(.sample()) == Self.later("the helper gave no answer in time"))
        try await FakeClaude.expectGone(in: folder)
    }

    @Test func programOfACancelledTryIsKilled() async throws {
        let folder = try TemporaryFolder()
        let helper = try Self.helper("sleep 600 &\necho $! > '\(folder.url.path)/child'\necho $$ > '\(folder.url.path)/pid'\nwait", in: folder)
        let sending = Task { await helper.send(.sample()) }

        await waitUntil(timeout: .seconds(30)) { ((try? Data(contentsOf: folder.url.appending(path: "pid"))) ?? Data()).last == UInt8(ascii: "\n") }
        sending.cancel()

        #expect(await sending.value == Self.later("the helper gave no answer in time"))
        try await FakeClaude.expectGone(in: folder)
    }

    /// A program that reads nothing and ends leaves the agent's process alone, which writing
    /// to it would end otherwise.
    @Test func programThatDoesNotReadHarmsNobody() async throws {
        let folder = try TemporaryFolder()
        let helper = try Self.helper("exec 0<&-\nprintf '{\"taken\":{}}'", in: folder)

        for _ in 0..<20 {
            #expect(await helper.send(.sample()) == .taken)
        }
    }

    @Test func programThatIsNotThereIsWorthAnotherTry() async {
        #expect(await PushHelper(executable: "/nowhere/zutto-session").send(.sample()) == Self.later("the helper could not be started"))
    }

    /// Two that are started at one time hold nothing of each other's: one that hangs does not
    /// keep the other's answer back.
    @Test func programsStartedTogetherHoldNothingOfEachOther() async throws {
        let folder = try TemporaryFolder()
        let quickFolder = try TemporaryFolder()
        let hanging = try Self.helper("sleep 600", in: folder)
        let quick = try Self.helper("printf '{\"taken\":{}}'", in: quickFolder, limit: .seconds(20))

        for _ in 0..<10 {
            let stuck = Task { await hanging.send(.sample()) }

            #expect(await quick.send(.sample()) == .taken)
            stuck.cancel()
            _ = await stuck.value
        }
    }

    /// After a restart every tab can have something to tell.
    @Test func noMoreThanAFewRunAtOnce() async throws {
        let folder = try TemporaryFolder()
        let script = """
            touch '\(folder.url.path)'/running-$$
            ls '\(folder.url.path)' | grep -c running >> '\(folder.url.path)/counts'
            sleep 0.1
            rm '\(folder.url.path)'/running-$$
            printf '{"taken":{}}'
            """
        let helper = try Self.helper(script, in: folder)
        let answers = await withTaskGroup(of: PushAnswer.self) { group in
            for _ in 0..<16 {
                group.addTask { await helper.send(.sample()) }
            }

            return await group.reduce(into: []) { $0.append($1) }
        }
        let counts = try String(contentsOf: folder.url.appending(path: "counts"), encoding: .utf8).split(separator: "\n").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        #expect(answers == Array(repeating: .taken, count: 16))
        #expect(counts.count == 16)
        #expect(try #require(counts.max()) <= PushHelper.mostAtOnce)
    }

    // MARK: The real program

    private static func realHelper() throws -> PushHelper {
        PushHelper(executable: try SessionSandbox.toolPath())
    }

    @Test func toolSendsTheMessage() async throws {
        let server = try PushServer(.answer(201), .problem(410, "removed"), .hangUp)

        defer {
            server.close()
        }

        let helper = try Self.realHelper()
        let message = PushMessage.sample(for: server.endpoint)

        #expect(await helper.send(message) == .taken)
        #expect(server.requests.first?.body == message.body)
        #expect(server.requests.first?.headers["topic"] == message.topic)
        #expect(server.requests.first?.headers["authorization"] == "Bearer \(message.address)")
        #expect(await helper.send(message) == .removed)

        guard case .later(nil, _) = await helper.send(message) else {
            Issue.record("a server that hangs up")

            return
        }
    }

    /// By hand there is no pipe on its input: it says how it is started, and waits for
    /// nothing.
    @Test func toolWithoutAMessageSaysHowItIsStarted() async throws {
        let run = try await ToolRun.result(of: SessionSandbox.toolPath(), arguments: [DaemonProgram.pushWord])

        #expect(run.status == EX_USAGE)
    }
}
