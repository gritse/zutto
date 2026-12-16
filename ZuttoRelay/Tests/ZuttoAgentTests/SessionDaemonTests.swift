//
//  SessionDaemonTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The daemon as it serves, in the test's own process: a listener in a folder of the
/// test's, signals the test feeds, and a `start` that starts nothing and records what
/// it was asked. Whoever asks is the app's own connection, or a line written by hand.
///
/// The real program, started by the system's way of starting one, is in
/// `SessionDaemonProgramTests`.
@Suite(.serialized)
@MainActor
struct SessionDaemonTests {
    /// A daemon that serves inside the test's process.
    @MainActor
    private final class Served {
        static let hello = DaemonReply.hello(
            build: ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5"),
            pid: 77,
            executable: "/Users/me/Library/Application Support/Zutto/Agents/bc94/Zutto Agent.app/Contents/MacOS/Zutto Agent"
        )

        let folder: TemporaryFolder
        let path: String
        let signals: AsyncStream<Int32>.Continuation
        let connection: SessionDaemonConnection

        /// The sockets it was asked to start a session on, in order.
        private(set) var asked: [String] = []

        /// What starting a session comes to.
        var outcome = SessionStarter.Outcome.started(4321)

        /// How many sessions it says it holds.
        var sessions = 0

        /// Held before a start answers, when a test wants one to take its time.
        var whileStarting: (() async -> Void)?

        /// The status the daemon exits with, once it has.
        private(set) var exit: Task<Int32, Never>?

        init(requestTime: Duration = .seconds(5), socketLook: Duration = .seconds(600)) throws {
            let folder = try TemporaryFolder()
            let (signals, signalled) = AsyncStream.makeStream(of: Int32.self)

            self.folder = folder
            self.signals = signalled
            path = folder.url.path + "/d"

            // Long: at the start of a full run the main actor is busy for seconds,
            // and an answer that is late is none of these tests' failures.
            connection = SessionDaemonConnection(path: path, limits: .patient)

            let listener = try SessionListener(path: path)

            exit = Task {
                await SessionDaemon.serve(
                    listener: listener,
                    signals: signals,
                    hello: Self.hello,
                    requestTime: requestTime,
                    socketLook: socketLook,
                    log: .none,
                    work: DaemonWork(
                        start: { @MainActor socket in
                            self.asked.append(socket)

                            await self.whileStarting?()

                            return self.outcome
                        },
                        sessions: { @MainActor in
                            self.sessions
                        }
                    )
                )
            }
        }

        /// Stops the daemon, as the system does.
        func end() async {
            signals.yield(SIGTERM)

            _ = await exit?.value
        }

        /// Writes bytes to the daemon on a connection of their own, and reads what
        /// it answers until it closes the connection.
        func answer(to bytes: [UInt8]) async throws -> String {
            let descriptor = try SessionSocket.connect(to: path)

            defer {
                close(descriptor)
            }

            DescriptorPipes.write(bytes, to: descriptor)

            return String(decoding: await DescriptorPipes.readToEnd(of: descriptor).bytes, as: UTF8.self)
        }

        func answer(to line: String) async throws -> String {
            try await answer(to: Array((line + "\n").utf8))
        }
    }

    // MARK: Requests

    @Test func helloSaysWhichBuildTheDaemonIsAndWhereItsProgramIs() async throws {
        let daemon = try Served()

        #expect(try await daemon.connection.hello() == DaemonHello(
            build: "bc945e6c102b83b836e3e92d5a008b9c773810b5",
            executable: "/Users/me/Library/Application Support/Zutto/Agents/bc94/Zutto Agent.app/Contents/MacOS/Zutto Agent",
            pid: 77
        ))
        #expect(daemon.asked.isEmpty)

        await daemon.end()
    }

    @Test func sessionsAreAnsweredAsHowManyItHolds() async throws {
        let daemon = try Served()

        #expect(try await daemon.connection.sessions() == 0)

        daemon.sessions = 3

        #expect(try await daemon.connection.sessions() == 3)
        #expect(daemon.asked.isEmpty)

        await daemon.end()
    }

    @Test func startHandsOnTheSocketAndAnswersWithTheSessionsProcess() async throws {
        let daemon = try Served()

        #expect(try await daemon.connection.start(socket: "/t/zutto/one") == 4321)
        #expect(daemon.asked == ["/t/zutto/one"])

        await daemon.end()
    }

    @Test func sessionThatCouldNotBeStartedIsAnsweredWithItsStatusAndWhatWentWrong() async throws {
        let daemon = try Served()

        daemon.outcome = .failed(SessionExitStatus.noAnswer, "the session did not listen in time")

        await #expect(throws: DaemonAskError.refused(status: SessionExitStatus.noAnswer, message: "the session did not listen in time")) {
            try await daemon.connection.start(socket: "/t/zutto/one")
        }

        await daemon.end()
    }

    /// A request names a socket by its absolute path, and nothing else of a
    /// session: what does not is refused before anything is started.
    @Test(arguments: [
        "{\"ask\":\"start\"}",
        "{\"ask\":\"start\",\"socket\":\"relative/socket\"}",
        "{\"ask\":\"start\",\"socket\":\"\"}",
        "{\"ask\":\"start\",\"socket\":\"/" + String(repeating: "s", count: 120) + "\"}",
    ])
    func startWithoutASocketItCanListenOnIsRefusedAndStartsNothing(line: String) async throws {
        let daemon = try Served()
        let reply = DaemonLine.decoded(DaemonReply.self, from: Array(try await daemon.answer(to: line).utf8))

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(reply?.pid == nil)
        #expect(daemon.asked.isEmpty)

        await daemon.end()
    }

    @Test(arguments: ["{\"ask\":\"list\"}", "{\"ask\":\"restart\"}", "{\"ask\":\"end\",\"socket\":\"/t/s\"}", "{\"ask\":\"\"}"])
    func askThatIsNotKnownIsAnsweredWithTheStatusForIt(line: String) async throws {
        let daemon = try Served()

        #expect(try await daemon.answer(to: line) == "{\"status\":64}\n")
        #expect(daemon.asked.isEmpty)

        await daemon.end()
    }

    @Test func fieldThatIsNotKnownIsSkipped() async throws {
        let daemon = try Served()
        let answer = try await daemon.answer(to: "{\"ask\":\"hello\",\"version\":9,\"later\":[1,2]}")

        #expect(answer == String(decoding: DaemonLine.encoded(Served.hello), as: UTF8.self))

        await daemon.end()
    }

    @Test(arguments: ["not json", "", "[1,2]", "{\"ask\":"])
    func lineThatIsNoRequestIsAnsweredWithTheStatusForIt(line: String) async throws {
        let daemon = try Served()

        #expect(try await daemon.answer(to: line) == "{\"status\":64}\n")

        await daemon.end()
    }

    @Test func lineOverTheLimitIsRefusedWithoutWaitingForItsEnd() async throws {
        let daemon = try Served()
        let answer = try await daemon.answer(to: [UInt8](repeating: UInt8(ascii: "a"), count: DaemonLine.maxLength + 1))
        let reply = DaemonLine.decoded(DaemonReply.self, from: Array(answer.utf8))

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(answer.hasSuffix("\n"))

        await daemon.end()
    }

    /// Whoever connects and says nothing is let go of after a while, with no answer.
    @Test func connectionThatSendsNoLineInTimeIsClosedWithoutAnAnswer() async throws {
        let daemon = try Served(requestTime: .milliseconds(100))

        #expect(try await daemon.answer(to: Array("{\"ask\":\"hel".utf8)).isEmpty)
        // The daemon serves on.
        #expect(try await daemon.connection.hello().pid == 77)

        await daemon.end()
    }

    /// Each connection is answered by itself: a session that is slow to listen
    /// holds up nobody else's question.
    @Test func startThatTakesItsTimeHoldsUpNoOtherConnection() async throws {
        let daemon = try Served()
        let (held, release) = AsyncStream.makeStream(of: Void.self)

        daemon.whileStarting = {
            for await _ in held {
                return
            }
        }

        let slow = Task {
            try await daemon.connection.start(socket: "/t/zutto/slow")
        }

        await waitUntil(timeout: .seconds(60)) { daemon.asked == ["/t/zutto/slow"] }

        #expect(try await daemon.connection.hello().pid == 77)

        release.yield()

        #expect(try await slow.value == 4321)

        await daemon.end()
    }

    // MARK: Its end

    @Test func sigtermEndsTheDaemonAndRemovesItsSocket() async throws {
        let daemon = try Served()

        #expect(SocketByHand.isSocket(at: daemon.path))

        daemon.signals.yield(SIGTERM)

        #expect(await daemon.exit?.value == SessionDaemon.Status.terminated)
        #expect(SessionDaemon.Status.terminated == 143)
        #expect(!FileManager.default.fileExists(atPath: daemon.path))

        await #expect(throws: DaemonAskError.self) {
            try await daemon.connection.hello()
        }
    }

    @Test func socketWhoseFileWasDeletedIsMadeAgainAtSIGUSR1() async throws {
        let daemon = try Served()

        unlink(daemon.path)
        daemon.signals.yield(SIGUSR1)

        await waitUntil(timeout: .seconds(60)) { SocketByHand.isSocket(at: daemon.path) }

        #expect(try await daemon.connection.hello().pid == 77)

        await daemon.end()
    }

    /// The daemon stays for weeks: it looks by itself whether its socket's file is
    /// still there, and nobody has to tell it.
    @Test func socketWhoseFileWasDeletedIsMadeAgainWithoutBeingTold() async throws {
        let daemon = try Served(socketLook: .milliseconds(20))

        unlink(daemon.path)

        await waitUntil(timeout: .seconds(60)) { SocketByHand.isSocket(at: daemon.path) }

        #expect(try await daemon.connection.hello().pid == 77)

        await daemon.end()
    }

    /// No status the daemon exits with is 0: the system starts it again after any
    /// end it did not ask for itself.
    @Test func noStatusOfTheDaemonIsSuccess() {
        let statuses = [
            SessionDaemon.Status.socketTaken, SessionDaemon.Status.cannotListen,
            SessionDaemon.Status.noBuild, SessionDaemon.Status.terminated,
        ]

        #expect(statuses == [73, 69, 70, 143])
    }

    // MARK: Listening

    @Test func secondDaemonOnASocketEndsWithTheStatusForItAndLeavesTheFirst() async throws {
        let daemon = try Served()

        switch SessionDaemon.listen(on: daemon.path, log: .none) {
        case .success(let second):
            second.close()
            Issue.record("a second daemon listens on the socket of the first")

        case .failure(let failure):
            #expect(failure.status == SessionDaemon.Status.socketTaken)
        }

        #expect(try await daemon.connection.hello().pid == 77)

        await daemon.end()
    }

    @Test func socketThatCannotBeListenedOnEndsTheDaemonWithAnotherStatus() throws {
        let folder = try TemporaryFolder()

        // A folder that is open to others is no place for a socket.
        chmod(folder.url.path, 0o755)

        switch SessionDaemon.listen(on: folder.url.path + "/d", log: .none) {
        case .success(let listener):
            listener.close()
            Issue.record("the daemon listens in a folder that is open to others")

        case .failure(let failure):
            #expect(failure.status == SessionDaemon.Status.cannotListen)
        }
    }
}
