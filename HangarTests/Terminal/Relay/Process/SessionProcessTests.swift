//
//  SessionProcessTests.swift
//  HangarTests
//

import Darwin
import Testing
@testable import Hangar

/// What a session process does once it has its descriptors, run inside the test
/// process: `serve` over two real pipes, with a shell that starts nothing, and the
/// test as the window at the pipes' other ends. The signals are a stream the test
/// feeds, so none is sent.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
@Suite(.serialized)
@MainActor
struct SessionProcessTests {
    /// A session that is being served, and what the test holds of it.
    private struct Served {
        /// The window's end of the connection.
        let window: DescriptorTransport

        let shell: FakeShell
        let log: LogLines

        /// Where the test puts a signal for the process.
        let signals: AsyncStream<Int32>.Continuation

        /// Ends with the status the process would exit with.
        let serving: Task<Int32, Never>
    }

    private func serve() -> Served {
        let toSession = DescriptorPipes.pipe()
        let toWindow = DescriptorPipes.pipe()
        let shell = FakeShell()
        let log = LogLines()
        let (signals, signal) = AsyncStream.makeStream(of: Int32.self)

        let serving = Task {
            await SessionProcess.serve(
                reading: toSession.reading,
                writing: toWindow.writing,
                session: RelaySession(shell: shell),
                signals: signals,
                log: log.log
            )
        }

        return Served(
            window: DescriptorTransport(reading: toWindow.reading, writing: toSession.writing),
            shell: shell,
            log: log,
            signals: signal,
            serving: serving
        )
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    // MARK: The connection ends

    /// The window lets go: the process exits with success, and its shell is ended,
    /// because at this step a session does not outlive its window.
    @Test func windowThatLetsGoEndsTheProcessWithSuccessAndItsShell() async {
        let served = serve()
        let client = SessionClient(transport: served.window)
        var shown: [RelayOutput] = []

        client.show(bytes("served"))

        for await output in client.outputs {
            shown.append(output)

            break
        }

        client.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(shown == [.appPrinted(bytes("served"))])
        #expect(served.shell.calls == [.end])
        #expect(served.log.contains("let go of the session"))
        #expect(served.log.errors.isEmpty)
    }

    /// The window goes without a word, as an app that quits or crashes does: its
    /// descriptors close, and that alone ends the process and its shell.
    @Test(arguments: [false, true])
    func windowThatVanishesEndsTheProcessWithSuccessAndItsShell(insideAFrame: Bool) async {
        let served = serve()
        let window = WirePeer(served.window)

        window.send(.hello(.current))

        // The session's hello, and what the shell is to the system.
        await waitUntil { window.frameCount == 2 }

        if insideAFrame {
            window.send(bytes: [1, 0, 0, 0, 0, 9, 0])
        }

        served.window.close()

        #expect(await served.serving.value == EXIT_SUCCESS)
        #expect(served.shell.calls == [.end])
        #expect(served.log.contains(insideAFrame ? "cut in the middle of a frame" : "connection to the window ended"))
    }

    /// The process does not exit before its last words left: a window that sent what
    /// cannot be read still reads why the connection ended, and then the end.
    @Test func reasonTheConnectionEndedIsReadByTheWindowBeforeTheEnd() async throws {
        let served = serve()
        let window = WirePeer(served.window)

        window.send(.attach)

        #expect(await served.serving.value == EXIT_SUCCESS)

        await waitUntil { window.hasEnded }

        #expect(window.hasEnded)
        #expect(try window.events() == [.hello(.current), .closed(WireClose(.helloExpected))])
        #expect(served.log.hasError("cannot be read"))
        #expect(served.shell.calls == [.end])

        served.window.close()
    }

    // MARK: Signals

    /// A signal ends the shell and the connection, and the process exits with the
    /// status a program ended by that signal has.
    @Test(arguments: [(SIGTERM, Int32(143)), (SIGHUP, Int32(129))])
    func signalEndsTheShellAndTheConnection(signal: Int32, status: Int32) async {
        let served = serve()
        let window = WirePeer(served.window)

        window.send(.hello(.current))

        // The session's hello, and what the shell is to the system.
        await waitUntil { window.frameCount == 2 }

        served.signals.yield(signal)

        #expect(await served.serving.value == status)

        await waitUntil { window.hasEnded }

        #expect(window.hasEnded)
        #expect(served.shell.calls.contains(.end))
        #expect(served.log.contains("Signal \(signal) arrived"))

        served.window.close()
    }

    /// A stream of signals that ends is no signal: the process serves on.
    @Test func streamOfSignalsThatEndsIsNoSignal() async {
        let served = serve()
        let window = WirePeer(served.window)

        served.signals.finish()
        window.send(.hello(.current))
        window.send(.show(bytes("still served")))

        await waitUntil { window.frameCount == 3 }

        #expect(window.frameCount == 3)

        window.send(.close)

        #expect(await served.serving.value == EXIT_SUCCESS)

        served.window.close()
    }

    // MARK: A shell that takes its time

    /// The process stays until its shell is gone, because what kills a shell that
    /// ignores the hangup runs in the process.
    @Test func processStaysUntilItsShellIsGone() async {
        let served = serve()
        let window = WirePeer(served.window)
        let isOver = Flag()

        served.shell.become(ShellProcesses(shell: 500, foreground: 500))
        window.send(.hello(.current))
        window.send(.close)

        let waiting = Task {
            let status = await served.serving.value

            isOver.raise()

            return status
        }

        await waitUntil { served.shell.calls == [.end] }
        try? await Task.sleep(for: .milliseconds(300))

        #expect(!isOver.isRaised)

        served.shell.become(nil)

        #expect(await waiting.value == EXIT_SUCCESS)

        served.window.close()
    }

    // MARK: The command line

    @Test(arguments: [
        ["hangar-session"],
        ["hangar-session", "serve"],
        ["hangar-session", "stdio", "more"],
        ["hangar-session", "--help"],
        [],
    ])
    func anythingButStdioIsAnsweredWithTheUsage(arguments: [String]) async {
        let log = LogLines()

        #expect(await SessionProcess.run(arguments: arguments, log: log.log) == EX_USAGE)
        #expect(log.lines.isEmpty)
    }
}
