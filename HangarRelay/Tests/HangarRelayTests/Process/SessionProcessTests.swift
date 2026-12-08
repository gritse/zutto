//
//  SessionProcessTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What a session does once it listens, run inside the test process: `serve` on a
/// listener in a folder of the test's own, with a shell that starts nothing, and the
/// test as one window after another, connecting to the socket. The signals are a
/// stream the test feeds, so none is sent, and the times a session waits are short.
///
/// The real program, started with `hangar-session start`, is in `SessionToolTests`.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
@Suite(.serialized)
@MainActor
struct SessionProcessTests {
    /// A session that is being served, and what the test holds of it.
    private struct Served {
        /// Holds the folder the socket is in, which goes with it.
        let folder: TemporaryFolder

        let path: String
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
        let log: LogLines

        /// Where the test puts a signal for the session.
        let signals: AsyncStream<Int32>.Continuation

        /// Ends with the status the process would exit with.
        let serving: Task<Int32, Never>

        /// Raised once the session is done.
        let isOver: Flag
    }

    /// Times no test runs into, but for the ones it shortens.
    private nonisolated static var patient: SessionTimes {
        var times = SessionTimes()

        times.firstWindow = .seconds(300)
        times.socketCheck = .seconds(300)
        times.socketCheckTolerance = .zero

        return times
    }

    private func serve(times: SessionTimes = SessionProcessTests.patient, shell start: ShellStart? = nil) throws -> Served {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let inbox = RelayInbox()
        let shell = FakeShell()
        let session = RelaySession(inbox: inbox, shell: shell)
        let log = LogLines()
        let listener = try SessionListener(path: path, log: log.log)
        let (signals, signal) = AsyncStream.makeStream(of: Int32.self)
        let isOver = Flag()

        let serving = Task {
            let status = await SessionProcess.serve(
                listener: listener,
                session: session,
                signals: signals,
                times: times,
                log: log.log,
                shell: start
            )

            // A process would exit here. In a test the session is let go of.
            session.close()
            isOver.raise()

            return status
        }

        return Served(
            folder: folder,
            path: path,
            session: session,
            inbox: inbox,
            shell: shell,
            log: log,
            signals: signal,
            serving: serving,
            isOver: isOver
        )
    }

    /// Connects a window to the session's socket, which says nothing yet.
    private func connect(to served: Served) throws -> WirePeer {
        WirePeer(try #require(DescriptorTransport(socket: try SessionSocket.connect(to: served.path))))
    }

    /// Connects a window that says `hello`, and waits for what a session answers it
    /// with: its own `hello`, and what the shell is to the system.
    private func greet(_ served: Served) async throws -> WirePeer {
        let window = try connect(to: served)

        window.send(.hello(.current))

        await waitUntil { window.frameCount == 2 }

        return window
    }

    /// A window that had the shell started, which the test's shell then counts as
    /// running.
    private func greetAndStartTheShell(of served: Served) async throws -> WirePeer {
        let window = try await greet(served)

        served.shell.become(Self.atPrompt)
        window.send(.start(.sample))

        await waitUntil { window.frameCount == 3 }

        return window
    }

    /// The shell ends, as the session side hears of it.
    private func endTheShell(of served: Served) {
        served.shell.become(nil)
        served.inbox.put(.shellExited(code: 0))
    }

    /// Tells the session to end, and has its shell end once the session has taken
    /// that in: a shell that ended before would be the reason the session is done.
    ///
    /// - Returns: The status the process would exit with.
    private func terminate(_ served: Served) async -> Int32 {
        served.signals.yield(SIGTERM)

        await waitUntil { served.log.contains("Signal \(SIGTERM) arrived") }

        endTheShell(of: served)

        return await served.serving.value
    }

    private static let atPrompt = ShellProcesses(shell: 500, foreground: 500)

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    // MARK: A window goes, and the shell runs

    /// How a connection ends.
    enum Ending: CaseIterable {
        /// The window lets go.
        case close

        /// The connection ends without a word, as when the app quits or crashes.
        case endOfStream

        /// The window sends what cannot be read.
        case unreadable
    }

    /// However its connection ends, a session whose shell runs goes on without a
    /// window, and serves the next one, which is told what the shell is.
    @Test(arguments: Ending.allCases)
    func sessionWhoseShellRunsGoesOnWithoutItsWindowAndServesTheNext(ending: Ending) async throws {
        let served = try serve()
        let first = try await greetAndStartTheShell(of: served)

        switch ending {
        case .close:
            first.send(.close)

        case .endOfStream:
            first.close()

        case .unreadable:
            first.send(.hello(.current))
        }

        await waitUntil { served.log.contains("No window is connected: the shell runs on") }

        #expect(served.log.contains("No window is connected: the shell runs on"))

        let second = try await greet(served)

        #expect(try second.events() == [.hello(.current), .output(.processesChanged(Self.atPrompt))])
        #expect(!served.isOver.isRaised)
        #expect(FileManager.default.fileExists(atPath: served.path))

        if ending == .unreadable {
            await waitUntil { first.hasEnded }

            #expect(try first.events().last == .closed(WireClose(.helloRepeated)))
        }

        // The shell ends with its window there: the session serves on until that
        // window goes, which is when the app has said what it has to say.
        endTheShell(of: served)
        second.send(.show(bytes("the shell ended")))

        await waitUntil { (try? second.events().last) == .output(.appPrinted(bytes("the shell ended"))) }

        #expect(!served.isOver.isRaised)

        second.send(.close)

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.log.contains("The window is gone, and no shell runs: the session ends"))

        first.close()
        second.close()
    }

    /// A second window takes the place of the first, which is told so, and the
    /// session goes on with the second.
    @Test func secondWindowReplacesTheFirstAndTheSessionGoesOn() async throws {
        let served = try serve()
        let first = try await greetAndStartTheShell(of: served)
        let second = try await greet(served)

        await waitUntil { first.hasEnded }

        #expect(try first.events().last == .closed(.replacedByAnotherWindow))
        #expect(try second.events() == [.hello(.current), .output(.processesChanged(Self.atPrompt))])
        #expect(!served.isOver.isRaised)

        #expect(await terminate(served) == 128 + SIGTERM)

        first.close()
        second.close()
    }

    // MARK: A window goes, and no shell runs

    /// A session without a shell ends with its window, also with one that never said
    /// who it is: nothing is left to keep.
    @Test(arguments: [true, false])
    func sessionWithoutAShellEndsWithItsWindow(saysHello: Bool) async throws {
        let served = try serve()
        let window = saysHello ? try await greet(served) : try connect(to: served)

        await waitUntil { window.frameCount >= 1 }

        window.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.shell.calls.isEmpty)
    }

    /// What a session says last is read by its window before the session is gone:
    /// here the reason it ended the connection for.
    @Test func reasonTheConnectionEndedIsReadByTheWindowOfASessionThatEnds() async throws {
        let served = try serve()
        let window = try connect(to: served)

        window.send(.attach)

        #expect(await served.serving.value == EXIT_SUCCESS)

        await waitUntil { window.hasEnded }

        #expect(try window.events() == [.hello(.current), .closed(WireClose(.helloExpected))])

        window.close()
    }

    // MARK: The shell ends, and no window is connected

    @Test func sessionEndsWhenItsShellEndsWithNoWindowConnected() async throws {
        let served = try serve()
        let window = try await greetAndStartTheShell(of: served)

        window.close()

        await waitUntil { served.log.contains("No window is connected") }

        #expect(!served.isOver.isRaised)

        endTheShell(of: served)

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.log.contains("The shell ended, and no window is connected: the session ends"))
    }

    // MARK: A holder of the catalog's

    /// A session handed its shell at its start has it before any window comes, so
    /// the time for a first window does not end it; its shell's end does, as with
    /// no window connected.
    @Test func sessionThatStartedItsOwnShellOutlivesTheTimeForAFirstWindowUntilTheShellEnds() async throws {
        var times = Self.patient

        times.firstWindow = .milliseconds(100)

        let served = try serve(times: times, shell: ShellStart(executable: "/bin/cat", environment: [], name: "cat", directory: "/"))

        await waitUntil { served.log.contains("The shell is started by the session itself") }

        try await Task.sleep(for: .milliseconds(500))

        #expect(!served.isOver.isRaised)
        #expect(served.shell.calls.contains(.start(executable: "/bin/cat", environment: [], name: "cat", directory: "/")))

        endTheShell(of: served)

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(served.log.contains("The shell ended, and no window is connected: the session ends"))
    }

    // MARK: Nobody comes

    /// Whoever started the session went before it connected: the session ends by
    /// itself, and leaves nothing.
    @Test func sessionNobodyConnectsToEndsAfterAWhile() async throws {
        var times = Self.patient

        times.firstWindow = .milliseconds(100)

        let served = try serve(times: times)

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.log.contains("No window came, and no shell was started: the session ends"))
    }

    /// The time is for a first window alone: a session that has one goes on, also
    /// before its shell was started.
    @Test func sessionWithAWindowGoesOnWhenTheTimeForAFirstWindowRanOut() async throws {
        var times = Self.patient

        // Long enough for the window to have said hello before it, also when the
        // tests of other suites keep the main actor busy.
        times.firstWindow = .seconds(1)

        let served = try serve(times: times)
        let window = try await greet(served)

        try await Task.sleep(for: .milliseconds(1500))

        window.send(.show(bytes("still served")))

        await waitUntil { window.frameCount == 3 }

        #expect(try window.events().last == .output(.appPrinted(bytes("still served"))))
        #expect(!served.isOver.isRaised)

        window.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
    }

    // MARK: Signals

    /// SIGTERM means "end the session", shell included: the socket goes first, the
    /// window is told why with the last frame it gets, the shell is ended, and the
    /// session stays until the shell is gone.
    @Test func sigtermEndsTheSessionAndItsShellAndTellsTheWindow() async throws {
        let served = try serve()
        let window = try await greetAndStartTheShell(of: served)

        served.signals.yield(SIGTERM)

        await waitUntil { window.hasEnded && served.shell.calls.contains(.end) }

        #expect(try window.events().last == .closed(.sessionTerminated))
        #expect(served.shell.calls.contains(.end))
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.log.contains("Signal \(SIGTERM) arrived"))

        // What kills a shell that ignores the hangup runs in the process, so the
        // process stays for it. What shows that it stays is waited for: the socket
        // is gone, and the window read its end.
        #expect(!served.isOver.isRaised)

        endTheShell(of: served)

        #expect(await served.serving.value == 128 + SIGTERM)

        window.close()
    }

    @Test func sigtermEndsASessionWithoutAShellAtOnce() async throws {
        let served = try serve()

        served.signals.yield(SIGTERM)

        #expect(await served.serving.value == 128 + SIGTERM)
        #expect(!FileManager.default.fileExists(atPath: served.path))
        #expect(served.shell.calls == [.end])
    }

    /// A shell that does not end in time is left behind, and the log says so.
    @Test func shellThatDoesNotEndInTimeIsLeftBehind() async throws {
        var times = Self.patient

        times.shell = .milliseconds(100)

        let served = try serve(times: times)
        let window = try await greetAndStartTheShell(of: served)

        served.signals.yield(SIGTERM)

        #expect(await served.serving.value == 128 + SIGTERM)
        #expect(served.log.hasError("The shell did not end in time"))

        window.close()
    }

    /// A hangup is nothing to a session, and neither is a signal nobody watches for.
    @Test(arguments: [SIGHUP, SIGUSR2])
    func otherSignalsEndNothing(signal: Int32) async throws {
        let served = try serve()
        let window = try await greet(served)

        served.signals.yield(signal)
        window.send(.show(bytes("still served")))

        await waitUntil { window.frameCount == 3 }

        #expect(try window.events().last == .output(.appPrinted(bytes("still served"))))
        #expect(!served.isOver.isRaised)

        window.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
    }

    /// A stream of signals that ends is no signal: the session serves on.
    @Test func streamOfSignalsThatEndsIsNoSignal() async throws {
        let served = try serve()

        served.signals.finish()

        let window = try await greet(served)

        window.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
    }

    // MARK: The socket's file goes

    /// SIGUSR1 has the session look at its socket: one whose file is gone is made
    /// again, and a window that is connected stays so.
    @Test func sigusr1MakesASocketAgainWhoseFileIsGone() async throws {
        let served = try serve()
        let window = try await greetAndStartTheShell(of: served)

        unlink(served.path)
        served.signals.yield(SIGUSR1)

        // The log says so once the socket is at its path again and listens.
        await waitUntil { served.log.contains("The socket was gone and is made again") }

        #expect(SocketByHand.isSocket(at: served.path))
        #expect(served.log.contains("The socket was gone and is made again"))

        window.send(.show(bytes("still served")))

        await waitUntil { (try? window.events().last) == .output(.appPrinted(bytes("still served"))) }

        #expect(!window.hasEnded)

        let second = try await greet(served)

        #expect(try second.events() == [.hello(.current), .output(.processesChanged(Self.atPrompt))])

        #expect(await terminate(served) == 128 + SIGTERM)

        window.close()
        second.close()
    }

    /// A session looks at its socket when its window goes: the app that quits cannot
    /// say that the file is gone, and the next launch would find no session.
    @Test func socketThatWentWhileAWindowWasConnectedIsMadeAgainWhenTheWindowGoes() async throws {
        let served = try serve()
        let window = try await greetAndStartTheShell(of: served)

        unlink(served.path)
        window.close()

        await waitUntil { SocketByHand.isSocket(at: served.path) }

        #expect(SocketByHand.isSocket(at: served.path))

        #expect(await terminate(served) == 128 + SIGTERM)
    }

    /// While no window is connected, the session looks again every so often: a tool
    /// that cleans temporary folders while the app is not running does not leave a
    /// session that nobody can find.
    @Test func sessionWithoutAWindowLooksAtItsSocketEverySoOften() async throws {
        var times = Self.patient

        times.socketCheck = .milliseconds(50)

        let served = try serve(times: times)
        let window = try await greetAndStartTheShell(of: served)

        window.close()

        await waitUntil { served.log.contains("No window is connected") }

        unlink(served.path)

        await waitUntil { SocketByHand.isSocket(at: served.path) }

        #expect(SocketByHand.isSocket(at: served.path))

        // And again, the next time it goes.
        unlink(served.path)

        await waitUntil { SocketByHand.isSocket(at: served.path) }

        #expect(SocketByHand.isSocket(at: served.path))

        let second = try await greet(served)

        #expect(try second.events().first == .hello(.current))

        #expect(await terminate(served) == 128 + SIGTERM)

        second.close()
    }

    // MARK: The bridge

    /// What `hangar-session connect` does with its two sides: bytes pass both ways
    /// as they are, and when one side ends, the other is closed after what was
    /// passed to it.
    @Test func bytesPassBothWaysUntilOneSideEndsAndThenTheOtherIsClosed() async throws {
        let (windowEnd, bridgeFromWindow) = DescriptorPipes.transports()
        let (bridgeToSession, sessionEnd) = DescriptorPipes.socketTransports()
        let window = WirePeer(windowEnd)
        let session = WirePeer(sessionEnd)

        let passing = Task {
            await SessionProcess.pass(between: bridgeFromWindow, and: bridgeToSession)
        }

        window.send(.hello(.current))
        session.tell(.hello(.current))
        window.send(.show(bytes("through the bridge")))

        await waitUntil { session.frameCount == 2 && window.frameCount == 1 }

        #expect(try session.requests() == [.hello(.current), .show(bytes("through the bridge"))])
        #expect(try window.events() == [.hello(.current)])

        // The session ends the connection, with a reason: the window reads it, and
        // then the end.
        session.tell(.closed(.sessionTerminated))
        session.close()

        await passing.value
        await waitUntil { window.hasEnded }

        #expect(window.hasEnded)
        #expect(try window.events().last == .closed(.sessionTerminated))

        window.close()
    }
}
