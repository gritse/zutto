//
//  SessionProcessLauncherTests.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar

/// The whole way a tab on the relay takes, with the real `hangar-session` from the
/// app the tests run in: the launcher starts the process, the client speaks the
/// session protocol to it over its standard input and output, and the test is the
/// window.
///
/// No shell is started, with one exception: one test has the process run `/bin/pwd`
/// where a shell would be, to see that the program starts another on a pty.
///
/// The tests run one after the other: each starts a process.
@Suite(.serialized)
@MainActor
struct SessionProcessLauncherTests {
    private let launcher = SessionProcessLauncher()

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// A session process, and a client that speaks to it as a tab's does.
    private struct Started {
        let client: SessionClient
        let pid: pid_t
        let ended: Task<SessionChildEnd, Never>
    }

    /// - Parameter hello: What the client says of itself.
    private func start(hello: WireHello = .current) throws -> Started {
        let child = try launcher.start(["stdio"], for: "a test")

        return Started(
            client: SessionClient(transport: launcher.transport(to: child), hello: hello),
            pid: child.pid,
            ended: child.ended
        )
    }

    // MARK: A process that serves

    /// What the window shows goes to the process, through its headless terminal, and
    /// what that terminal learned comes back: the two speak the protocol.
    @Test func sessionInAProcessOfItsOwnAnswersThroughTheProtocol() async throws {
        let child = try start()
        let seen = SeenOutputs(child.client)

        child.client.resize(to: .sample)
        child.client.show(bytes("\u{1B}]2;from the process\u{07}"))

        await waitUntil(timeout: .seconds(20)) { seen.outputs.count == 2 }

        #expect(child.pid > 0)
        #expect(seen.outputs == [
            .appPrinted(bytes("\u{1B}]2;from the process\u{07}")),
            .titleChanged("from the process"),
        ])
        #expect(child.client.loss == nil)

        child.client.close()

        #expect(await child.ended.value == .exited(EXIT_SUCCESS))
        #expect(child.client.loss == nil)
    }

    /// The window lets go without having asked for anything, as a tab that is
    /// closed at once does.
    @Test func processOfAWindowThatLetsGoExitsWithSuccess() async throws {
        let child = try start()

        child.client.close()

        #expect(await child.ended.value == .exited(EXIT_SUCCESS))
    }

    /// A client that is dropped closes the app's ends of the pipes, which is all
    /// that happens when the app quits or crashes: the process ends by itself.
    @Test func processOfAClientThatIsDroppedExitsWithSuccess() async throws {
        var child: Started? = try start()
        let ended = try #require(child?.ended)

        child = nil

        #expect(await ended.value == .exited(EXIT_SUCCESS))
    }

    // MARK: A process that goes away

    /// The process is killed, as by a crash: the tab's session is lost, and what the
    /// tab still asks of it neither does anything nor ends the app with SIGPIPE.
    @Test func processThatIsKilledIsALossAndWritingToItEndsNothing() async throws {
        let child = try start()
        let seen = SeenOutputs(child.client)

        child.client.show(bytes("\u{1B}]2;alive\u{07}"))

        await waitUntil(timeout: .seconds(20)) { seen.outputs.count == 2 }

        kill(child.pid, SIGKILL)

        #expect(await child.ended.value == .signalled(SIGKILL))

        await waitUntil { seen.hasEnded }

        #expect(seen.hasEnded)
        #expect(child.client.loss == .connectionLost)
        #expect(!child.client.isRunning)

        for _ in 0..<50 {
            child.client.write(bytes("typed into nothing")[...])
        }

        try await Task.sleep(for: .milliseconds(200))

        child.client.terminate()

        #expect(child.client.loss == .connectionLost)

        child.client.close()
    }

    /// SIGTERM ends the process in its own way: it ends its shell, closes the
    /// connection and exits with the status of a program ended by that signal.
    @Test func processThatIsToldToTerminateExitsWithTheSignalsStatus() async throws {
        let child = try start()
        let seen = SeenOutputs(child.client)

        child.client.show(bytes("\u{1B}]2;alive\u{07}"))

        await waitUntil(timeout: .seconds(20)) { seen.outputs.count == 2 }

        kill(child.pid, SIGTERM)

        #expect(await child.ended.value == .exited(128 + SIGTERM))

        await waitUntil { seen.hasEnded }

        #expect(child.client.loss == .connectionLost)

        child.client.close()
    }

    // MARK: Its last words

    /// The process does not exit before what it said last has left, also when its
    /// window is slow to read. The test is the window, by hand: it has the process
    /// show more than a pipe holds and reads none of it, sends what cannot be read,
    /// and only then reads. The reason the process ended the connection with is the
    /// last thing it wrote, behind everything the pipe had no room for. A process
    /// that exited once its server was done would have taken that with it.
    @Test func whatTheProcessSaysLastIsReadAlsoByAWindowThatReadsLate() async throws {
        let child = try launcher.start(["stdio"], for: "a test")
        let shown = Array(repeating: UInt8(ascii: "x"), count: 300 << 10)
        var frames = WindowRequest.hello(.current).frames + WindowRequest.show(shown).frames

        defer {
            close(child.reading)
            close(child.writing)
        }

        DescriptorFlags.setNoSigPipe(child.writing)
        DescriptorPipes.write(WireFrame.encoded(frames), to: child.writing)

        // The process has shown it and started to write it back once more waits in
        // the pipe than its hello: only then is what follows read after it, and
        // answered behind it.
        await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: child.reading) > 4096 }

        #expect(DescriptorPipes.bytesWaiting(on: child.reading) > 4096)

        // A second hello is what cannot be read here.
        frames = WindowRequest.hello(.current).frames
        DescriptorPipes.write(WireFrame.encoded(frames), to: child.writing)

        // The process is given a moment to exit too early, which it must not.
        try await Task.sleep(for: .milliseconds(500))

        let (arrived, ended) = await DescriptorPipes.readToEnd(of: child.reading)
        var reader = WireFrameReader()
        let events = try reader.read(arrived).events(emulator: EmulatorIdentity.current)

        #expect(ended)
        #expect(reader.isBetweenFrames)
        #expect(events.first == .hello(.current))
        #expect(events.contains(.output(.appPrinted(shown))))
        #expect(events.last == .closed(WireClose(.helloRepeated)))
        #expect(await child.ended.value == .exited(EXIT_SUCCESS))
    }

    /// A window of a version the process does not speak, as after an update of the
    /// app: the process says so with its end and exits, and what it said arrives.
    @Test func windowOfAnotherVersionIsToldSoBeforeTheProcessEnds() async throws {
        let child = try launcher.start(["stdio"], for: "a test")
        let transport = launcher.transport(to: child)
        let window = WirePeer(transport)
        let newer = WireHello(version: 9, minVersion: 9, features: [], emulator: EmulatorIdentity.current)

        window.send(.hello(newer))

        #expect(await child.ended.value == .exited(EXIT_SUCCESS))

        await waitUntil { window.hasEnded }

        #expect(try window.events() == [.hello(.current), .closed(.versionMismatch(session: .current, window: newer))])

        transport.close()
    }

    /// The same through a tab's client: the session is lost as one of another
    /// version, which is what the tab then says.
    @Test func sessionThatDoesNotSpeakTheWindowsVersionIsLostAsOneOfAnotherVersion() async throws {
        let newer = WireHello(version: 9, minVersion: 9, features: [], emulator: EmulatorIdentity.current)
        let child = try start(hello: newer)
        let seen = SeenOutputs(child.client)

        await waitUntil(timeout: .seconds(20)) { seen.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(child.client.loss == .otherVersion)
        #expect(await child.ended.value == .exited(EXIT_SUCCESS))
    }

    // MARK: A program on a pty

    /// The process starts what it is told to on a pty, where it is told to, and says
    /// what it printed and how it ended. `/bin/pwd` stands for the shell: it prints
    /// where it is and exits.
    @Test func processStartsAProgramOnAPtyWhereItIsTold() async throws {
        let folder = try TemporaryFolder()
        let child = try start()
        let seen = SeenOutputs(child.client)

        child.client.resize(to: .sample)
        child.client.start(executable: "/bin/pwd", environment: ["LANG=en_US.UTF-8"], name: "pwd", directory: folder.url.path)

        await waitUntil(timeout: .seconds(30)) { seen.outputs.contains(.shellExited(code: 0)) }

        #expect(seen.outputs.last == .shellExited(code: 0))
        #expect(seen.printed.contains(folder.url.lastPathComponent))
        #expect(seen.printed.hasSuffix("\r\n"))

        child.client.close()

        #expect(await child.ended.value == .exited(EXIT_SUCCESS))
    }

    // MARK: No process

    @Test func launcherWithoutTheProgramSaysThatItIsMissing() {
        let launcher = SessionProcessLauncher(executable: nil)

        #expect(throws: SessionLaunchError.missingExecutable) {
            try launcher.start(["stdio"], for: "a test")
        }
    }

    /// A program that is not there cannot be started, and no descriptor of the pipes
    /// that were made for it stays open.
    @Test func programThatIsNotThereCannotBeStarted() {
        let nowhere = URL(fileURLWithPath: "/nonexistent/hangar-session")
        let launcher = SessionProcessLauncher(executable: nowhere)

        do throws(SessionLaunchError) {
            _ = try launcher.start(["stdio"], for: "a test")

            Issue.record("A program that is not there was started")
        } catch {
            guard case .spawn(let reason) = error else {
                Issue.record("The failure was to be one of starting, but was \(error)")
                return
            }

            #expect(!reason.isEmpty)
        }
    }

    /// The app's own program is where the tests run, and `hangar-session` beside it.
    @Test func programComesInsideTheApp() throws {
        let program = try #require(Bundle.main.url(forAuxiliaryExecutable: "hangar-session"))
        let app = try #require(Bundle.main.executableURL)

        let folder = program.deletingLastPathComponent().resolvingSymlinksInPath().path
        let appFolder = app.deletingLastPathComponent().resolvingSymlinksInPath().path

        #expect(folder == appFolder, "hangar-session is in \(folder), and the app's program in \(appFolder)")
        #expect(FileManager.default.isExecutableFile(atPath: program.path))
    }
}
