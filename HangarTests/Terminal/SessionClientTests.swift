//
//  SessionClientTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// The window's end of the protocol, with the test as the session: it reads the frames
/// the client sends over a pipe in memory, and sends what a session would.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
@Suite(.serialized)
@MainActor
struct SessionClientTests {
    private let session: WirePeer
    private let client: SessionClient

    init() {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()

        session = WirePeer(sessionEnd)
        client = SessionClient(transport: windowEnd, hello: .sample)
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// The client's outputs, as they come, until the stream ends.
    @MainActor
    private final class Seen {
        var outputs: [RelayOutput] = []
        var hasEnded = false

        init(_ client: SessionClient) {
            Task { [outputs = client.outputs] in
                for await output in outputs {
                    self.outputs.append(output)
                }

                self.hasEnded = true
            }
        }
    }

    // MARK: Calls

    @Test func clientSaysHelloFirstWithoutWaitingForTheSessions() async throws {
        await waitUntil { session.frameCount > 0 }

        #expect(try session.requests() == [.hello(.sample)])
    }

    /// Every call is sent, as the request it is, in the order of the calls.
    @Test func everyCallIsSentInTheOrderItWasMade() async throws {
        client.resize(to: .sample)
        client.restyle(.sample)
        client.start(executable: "/bin/zsh", environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"], name: "-zsh", directory: "/Users/me")
        client.write(bytes("ls\r")[...])
        client.attach()
        client.show(bytes("message"))
        client.detach()
        client.clearProgramStatus()
        client.giveBack(4096)
        client.terminate()
        client.close()

        await waitUntil { session.hasEnded }

        #expect(try session.requests() == [
            .hello(.sample),
            .resize(.sample),
            .restyle(.sample),
            .start(.sample),
            .write(bytes("ls\r")),
            .attach,
            .show(bytes("message")),
            .detach,
            .clearProgramStatus,
            .giveBack(4096),
            .terminate,
            .close,
        ])
    }

    /// A slice of a larger array is written as its own bytes.
    @Test func sliceIsWrittenFromWhereItStarts() async throws {
        client.write(bytes("--ls\r")[2...])

        await waitUntil { session.frameCount == 2 }

        #expect(try session.requests().last == .write(bytes("ls\r")))
    }

    @Test func givingBackNothingSendsNothing() async throws {
        client.giveBack(0)
        client.attach()

        await waitUntil { session.frameCount == 2 }

        #expect(try session.requests() == [.hello(.sample), .attach])
    }

    // MARK: Outputs

    @Test func whatTheSessionTellsComesOutInOrder() async {
        let seen = Seen(client)

        let outputs: [RelayOutput] = [
            .shellPrinted(bytes("a\u{1B}\\b"), read: 4),
            .titleChanged("title"),
            .appPrinted(bytes("message")),
            .programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")]),
            .alternateScreenChanged(true),
            .detached,
            .shellPrinted([], read: 0),
            .painted(.sample),
            .shellFailedToStart("forkFailed(35)"),
            .shellExited(code: nil),
        ]

        session.tell(.hello(.sample))

        for output in outputs {
            session.tell(.output(output))
        }

        await waitUntil { seen.outputs.count == outputs.count }

        #expect(seen.outputs == outputs)
        #expect(!seen.hasEnded)
    }

    /// The window gives back what it was sent: an output says how many bytes it holds.
    @Test func outputOfTheShellSaysHowManyBytesItHolds() async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.tell(.output(.shellPrinted(bytes("abc"), read: 900)))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.shellPrinted(bytes("abc"), read: 3)])
    }

    /// A session with another build of SwiftTerm makes its fingerprints another way.
    @Test func fingerprintOfASessionWithAnotherEmulatorIsDropped() async {
        let seen = Seen(client)
        var other = WireHello.sample
        var expected = RelayPaint.sample

        other.emulator = "SwiftTerm+000000000000:"
        expected.fingerprint = nil

        session.tell(.hello(other))
        session.tell(.output(.painted(.sample)))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.painted(expected)])
    }

    // MARK: The shell's processes

    /// What the shell is to the system is what the session said last, and it is kept
    /// here for whoever asks, not handed on.
    @Test func processesAreTheOnesTheSessionSaidLast() async {
        let seen = Seen(client)
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)
        let inProgram = ShellProcesses(shell: 500, foreground: 612)

        #expect(!client.isRunning)
        #expect(client.processes == nil)

        session.tell(.hello(.sample))
        session.tell(.output(.processesChanged(atPrompt)))

        await waitUntil { client.processes == atPrompt }

        #expect(client.isRunning)
        #expect(client.processes == atPrompt)

        session.tell(.output(.processesChanged(inProgram)))

        await waitUntil { client.processes == inProgram }

        #expect(client.processes == inProgram)

        session.tell(.output(.processesChanged(nil)))
        session.tell(.output(.shellExited(code: 0)))

        await waitUntil { !seen.outputs.isEmpty }

        // By the time the window hears of the end, the shell does not run.
        #expect(!client.isRunning)
        #expect(client.processes == nil)
        #expect(seen.outputs == [.shellExited(code: 0)])
    }

    @Test(arguments: [true, false])
    func shellDoesNotRunOnceTheConnectionEnded(clientCloses: Bool) async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.tell(.output(.processesChanged(ShellProcesses(shell: 500, foreground: 500))))

        await waitUntil { client.isRunning }

        if clientCloses {
            client.close()
        } else {
            session.close()
        }

        await waitUntil { seen.hasEnded && !client.isRunning }

        #expect(!client.isRunning)
        #expect(client.processes == nil)
        #expect(seen.hasEnded)
    }

    // MARK: The end

    @Test func closingEndsTheOutputsAndTheConnection() async throws {
        let seen = Seen(client)

        client.close()

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.hasEnded)
        #expect(session.hasEnded)
        #expect(try session.requests() == [.hello(.sample), .close])
    }

    @Test func whatIsCalledAfterClosingIsDropped() async throws {
        client.close()
        client.show(bytes("late"))
        client.write(bytes("late")[...])
        client.terminate()
        client.close()

        await waitUntil { session.hasEnded }

        #expect(try session.requests() == [.hello(.sample), .close])
    }

    @Test func connectionThatEndsEndsTheOutputs() async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.tell(.output(.appPrinted(bytes("last"))))
        session.close()

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs == [.appPrinted(bytes("last"))])
        #expect(seen.hasEnded)
    }

    /// A client that nobody holds any more ends its connection, so the session's end
    /// notices, and lets go of the session.
    @Test func clientThatIsDroppedEndsTheConnection() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        var client: SessionClient? = SessionClient(transport: windowEnd, hello: .sample)

        await waitUntil { session.frameCount > 0 }

        #expect(client != nil)
        #expect(!session.hasEnded)

        client = nil

        await waitUntil { session.hasEnded }

        #expect(session.hasEnded)
    }

    /// The session ends the connection, with a reason: the outputs end.
    @Test func sessionThatEndsTheConnectionEndsTheOutputs() async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.tell(.closed(WireClose(.malformedCredit(3))))
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(seen.hasEnded)
    }

    // MARK: Versions

    /// The line the tab shows when its session cannot be spoken to.
    private var anotherVersion: RelayOutput {
        let message = String(localized: "This tab's session speaks another version of Hangar's session protocol.")

        return .appPrinted(bytes("\r\n\(message)\r\n"))
    }

    /// The line cannot go through the session, which is the one that is not
    /// understood, so it comes from the client itself.
    @Test func sessionOfAnotherVersionIsSaidInTheTerminalAndTheOutputsEnd() async {
        let seen = Seen(client)

        session.tell(.hello(WireHello(version: 3, minVersion: 2, features: [], emulator: "SwiftTerm")))
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs == [anotherVersion])
        #expect(seen.hasEnded)
        #expect(session.hasEnded)
    }

    /// A session that itself finds the two apart says so with its end.
    @Test func sessionThatRefusesTheWindowsVersionIsSaidInTheTerminal() async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.tell(.closed(.versionMismatch(session: .sample, window: .sample)))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs == [anotherVersion])
    }

    /// A newer session that still speaks this version is spoken to.
    @Test func newerSessionThatStillSpeaksThisVersionIsListenedTo() async {
        let seen = Seen(client)

        session.tell(.hello(WireHello(version: 4, minVersion: 1, features: ["images"], emulator: "SwiftTerm")))
        session.tell(.output(.appPrinted(bytes("read"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("read"))])
        #expect(!seen.hasEnded)
    }

    // MARK: What cannot be read

    /// The client says that it lets go, with an empty close, and ends.
    @Test(arguments: [
        [controlFrame(#"{"type":"title"}"#)],
        [controlFrame("not a message")],
        [WireFrame(.paint, payload: [1, 2, 3]), WireFrame(.terminal, payload: [65])],
        SessionEvent.hello(.sample).frames,
    ])
    func whatCannotBeReadEndsTheConnection(frames: [WireFrame]) async throws {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.send(frames)
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(seen.hasEnded)
        #expect(try session.requests() == [.hello(.sample), .close])
    }

    @Test func somethingBeforeTheSessionsHelloEndsTheConnection() async throws {
        let seen = Seen(client)

        session.tell(.output(.appPrinted(bytes("too early"))))
        session.tell(.hello(.sample))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(try session.requests().last == .close)
    }

    /// What a newer session says that this build does not know is skipped.
    @Test func frameThatIsNotKnownIsSkipped() async {
        let seen = Seen(client)

        session.tell(.hello(.sample))
        session.send([controlFrame(#"{"type":"bell"}"#), WireFrame(channel: 9, kind: 0, payload: [1])])
        session.tell(.output(.appPrinted(bytes("next"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("next"))])
        #expect(!seen.hasEnded)
    }
}
