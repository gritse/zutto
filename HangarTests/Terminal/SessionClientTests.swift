//
//  SessionClientTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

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
        let seen = SeenOutputs(client)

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
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.tell(.output(.shellPrinted(bytes("abc"), read: 900)))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.shellPrinted(bytes("abc"), read: 3)])
    }

    /// A session with another build of SwiftTerm makes its fingerprints another way.
    @Test func fingerprintOfASessionWithAnotherEmulatorIsDropped() async {
        let seen = SeenOutputs(client)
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
        let seen = SeenOutputs(client)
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
        let seen = SeenOutputs(client)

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
        let seen = SeenOutputs(client)

        client.close()

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.hasEnded)
        #expect(session.hasEnded)
        #expect(try session.requests() == [.hello(.sample), .close])
    }

    /// The window let go: the session is not lost to it, whatever ends the connection.
    @Test func closingIsNoLoss() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        client.close()

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(client.loss == nil)
        #expect(!client.isRunning)
    }

    /// The session was in the middle of a frame when the window let go. Over a real
    /// pipe that is how a close often finds it, and it is no loss either.
    @Test func closingWhileTheSessionWasInTheMiddleOfAFrameIsNoLoss() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.send(bytes: [1, 0, 0, 0, 0, 9, 0])

        // The half frame has arrived once what was sent after the hello before it has.
        client.close()

        await waitUntil { seen.hasEnded && session.hasEnded }

        try? await Task.sleep(for: .milliseconds(50))

        #expect(client.loss == nil)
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

    /// The connection ends and the window had not let go, as when the session's
    /// process is gone: the outputs end, and the session is lost.
    @Test(arguments: [false, true])
    func connectionThatEndsEndsTheOutputsAndIsALoss(insideAFrame: Bool) async {
        let seen = SeenOutputs(client)
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        session.tell(.hello(.sample))
        session.tell(.output(.processesChanged(atPrompt)))
        session.tell(.output(.appPrinted(bytes("last"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(client.loss == nil)
        #expect(client.processes == atPrompt)

        if insideAFrame {
            session.send(bytes: [1, 0, 0, 0, 0, 9, 0])
        }

        session.close()

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs == [.appPrinted(bytes("last"))])
        #expect(seen.hasEnded)
        #expect(client.loss == .sessionEnded)

        // A shell nobody can reach counts as not running, so a tab that is closed
        // then asks nothing.
        #expect(!client.isRunning)
        #expect(client.processes == nil)
    }

    /// The loss is known by the time the outputs end: whoever reads the end finds it.
    @Test func lossIsKnownWhenTheOutputsEnd() async {
        var lossAtTheEnd: SessionLoss?

        let reading = Task { [client] in
            for await _ in client.outputs {}

            lossAtTheEnd = client.loss
        }

        session.tell(.hello(.sample))
        session.close()

        await reading.value

        #expect(lossAtTheEnd == .sessionEnded)
    }

    /// What is called on a session that is lost goes nowhere, and ends nothing.
    @Test func whatIsCalledOnALostSessionIsDropped() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.close()

        await waitUntil { seen.hasEnded }

        client.write(bytes("typed")[...])
        client.resize(to: .sample)
        client.terminate()

        #expect(client.loss == .sessionEnded)

        // The tab is closed: the window lets go, of a session it had lost.
        client.close()

        #expect(client.loss == nil)
    }

    /// Over real pipes: the session's process goes, and nobody closes the client,
    /// because its tab stays open. The client's end of the connection is closed all
    /// the same, so the descriptor it wrote to is not kept for as long as the tab is.
    @Test func connectionThatWasLostIsClosedFromThisEndWhileTheClientStays() async {
        let toClient = DescriptorPipes.pipe()
        let fromClient = DescriptorPipes.pipe()
        let transport = DescriptorTransport(reading: toClient.reading, writing: fromClient.writing)
        let client = SessionClient(transport: transport, hello: .sample)
        let seen = SeenOutputs(client)

        close(toClient.writing)

        await waitUntil { seen.hasEnded }

        // What the client said, its hello, and then the end: it closed its end.
        let (said, ended) = await DescriptorPipes.readToEnd(of: fromClient.reading, timeout: .seconds(5))

        #expect(ended)
        #expect(!said.isEmpty)
        #expect(client.loss == .unreachable)

        close(fromClient.reading)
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
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.tell(.closed(WireClose(.malformedCredit(3))))
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(seen.hasEnded)
        #expect(client.loss == .protocolError)
    }

    /// Why the session ended the connection decides what the tab has lost. A reason
    /// this build does not know is a newer session's: the session is there and ended
    /// this connection, so the tab stays and says that it speaks otherwise. It is
    /// not a session that is gone, which a launch would replace with a second one.
    @Test(arguments: [
        (WireClose.replacedByAnotherWindow, SessionLoss.replaced),
        (.sessionTerminated, .sessionEnded),
        (WireClose(.helloRepeated), .protocolError),
        (.versionMismatch(session: .sample, window: .sample), .otherVersion),
        (WireClose(reason: "moved", message: "the session moved to another host"), .otherVersion),
        (WireClose(reason: "", message: ""), .otherVersion),
    ])
    func reasonTheSessionEndedTheConnectionForDecidesTheLoss(close: WireClose, loss: SessionLoss) async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.tell(.closed(close))

        await waitUntil { seen.hasEnded }

        #expect(client.loss == loss)
    }

    /// A connection that ends before the session said anything had no session to
    /// speak to at its other end: at launch, that is a session that is gone.
    @Test(arguments: [false, true])
    func connectionThatEndsBeforeTheSessionsHelloIsASessionThatCouldNotBeReached(insideAFrame: Bool) async {
        let seen = SeenOutputs(client)

        if insideAFrame {
            session.send(bytes: [0, 0, 0, 0, 0, 9, 0])
        }

        session.close()

        await waitUntil { seen.hasEnded }

        #expect(client.loss == .unreachable)
    }

    // MARK: A client before its connection

    /// A tab has its client before its session is started. What it tells it
    /// meanwhile waits, and goes out in order behind the hello when the connection
    /// is handed over.
    @Test func whatIsSentBeforeTheConnectionGoesOutInOrderBehindTheHello() async throws {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample)

        client.resize(to: .sample)
        client.start(executable: "/bin/zsh", environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"], name: "-zsh", directory: "/Users/me")
        client.write(bytes("ls\r")[...])

        #expect(client.loss == nil)
        #expect(!client.isRunning)

        client.connect(windowEnd)
        client.show(bytes("after"))

        await waitUntil { session.frameCount == 5 }

        #expect(try session.requests() == [
            .hello(.sample),
            .resize(.sample),
            .start(.sample),
            .write(bytes("ls\r")),
            .show(bytes("after")),
        ])

        // And what the session tells comes out, as with a client that was
        // connected from the start.
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.tell(.output(.appPrinted(bytes("told"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("told"))])

        client.close()
    }

    /// The tab closed while its session was being started. The connection that
    /// comes then is closed at once, with nothing said on it: the session finds
    /// that it has no window and no shell, and ends.
    @Test func connectionHandedToAClientThatWasClosedIsClosedAtOnce() async throws {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample)
        let seen = SeenOutputs(client)

        client.start(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/")
        client.close()

        await waitUntil { seen.hasEnded }

        client.connect(windowEnd)

        await waitUntil { session.hasEnded }

        #expect(session.hasEnded)
        #expect(session.frameCount == 0)
        #expect(client.loss == nil)
    }

    /// No session could be started: the client that waited for one is lost, for the
    /// reason it is told, and what it was told meanwhile goes nowhere.
    @Test func clientThatIsLostBeforeItsConnectionEndsItsOutputsWithTheLoss() async {
        let client = SessionClient(hello: .sample)
        let seen = SeenOutputs(client)

        client.start(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/")
        client.lose(.couldNotStart(.timedOut))

        await waitUntil { seen.hasEnded }

        #expect(seen.hasEnded)
        #expect(seen.outputs.isEmpty)
        #expect(client.loss == .couldNotStart(.timedOut))

        // A connection that comes after all is closed, and the first loss stays.
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)

        client.connect(windowEnd)
        client.lose(.sessionEnded)

        await waitUntil { session.hasEnded }

        #expect(session.frameCount == 0)
        #expect(client.loss == .couldNotStart(.timedOut))

        client.close()

        #expect(client.loss == nil)
    }

    /// A client that has its connection is told that the session is lost: the
    /// connection is closed, the outputs end, and the loss is the one it was told,
    /// whatever the end of the connection would have been taken for.
    @Test func clientThatIsLostAfterItsConnectionClosesItAndKeepsTheLossItWasTold() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))

        await waitUntil { session.frameCount > 0 }

        client.lose(.protocolError)

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.hasEnded)
        #expect(session.hasEnded)
        #expect(client.loss == .protocolError)
    }

    @Test func losingAClientThatWasClosedDoesNothing() {
        client.close()
        client.lose(.sessionEnded)

        #expect(client.loss == nil)
    }

    /// A session that took the connection and says nothing, as a process that is
    /// stopped does, is one that cannot be spoken to, after a while.
    @Test func sessionThatSaysNoHelloInTimeIsLostAsOneThatCannotBeSpokenTo() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample)
        let seen = SeenOutputs(client)

        client.connect(windowEnd, helloTimeout: .milliseconds(50))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(client.loss == .protocolError)
        #expect(session.hasEnded)

        client.close()
    }

    /// One that says hello in time is not, however long it then says nothing.
    @Test func sessionThatSaidHelloInTimeIsNotLostWhenTheTimeHasPassed() async throws {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample)
        let seen = SeenOutputs(client)

        // Long enough for the hello to be read before it, also when the tests of
        // other suites keep the main actor busy.
        client.connect(windowEnd, helloTimeout: .seconds(1))
        session.tell(.hello(.sample))

        try await Task.sleep(for: .milliseconds(1500))

        session.tell(.output(.appPrinted(bytes("still here"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("still here"))])
        #expect(client.loss == nil)

        client.close()
    }

    /// Over a link to another machine a session that says nothing in time may only
    /// be slow: it is lost as one that does not answer, which closing the tab does
    /// not take for one that cannot be spoken to.
    @Test func sessionThatSaysNoHelloInTimeIsLostAsWhateverTheConnectionSays() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample)
        let seen = SeenOutputs(client)

        client.connect(windowEnd, helloTimeout: .milliseconds(50), timeoutLoss: .noAnswer)

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(client.loss == .noAnswer)

        client.close()
    }

    /// Whoever made the connection is told when the session is lost for saying no
    /// `hello` in time, and only then: not for a session that spoke, and not for a
    /// client that was let go of meanwhile.
    @Test func whoeverMadeTheConnectionIsToldOfAHelloThatDidNotCome() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample, isOnThisMac: false)
        let seen = SeenOutputs(client)
        let told = Collected<Bool>()

        client.connect(windowEnd, helloTimeout: .milliseconds(50), timeoutLoss: .noAnswer, helloTimedOut: { told.add(true) })

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(client.loss == .noAnswer)
        #expect(told.all == [true])
    }

    @Test(arguments: [true, false])
    func nobodyIsToldOfATimeoutThatDidNotLoseTheSession(greets: Bool) async throws {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample, isOnThisMac: false)
        let told = Collected<Bool>()

        client.connect(windowEnd, helloTimeout: .milliseconds(200), timeoutLoss: .noAnswer, helloTimedOut: { told.add(true) })

        if greets {
            // The session speaks in time: nothing is lost.
            session.tell(.hello(.sample))
        } else {
            // The tab closes before the time is up: nothing is lost either.
            client.close()
        }

        try await Task.sleep(for: .milliseconds(600))

        #expect(told.all.isEmpty)
        #expect(client.loss == nil)

        client.close()
    }

    // MARK: A connection that a program carries

    /// A client whose connection ends without a word asks whoever knows how the
    /// program that carried it ended, and loses its session as that says.
    private func clientWithAJudge(
        saying loss: SessionLoss
    ) -> (client: SessionClient, session: WirePeer, seen: SeenOutputs, asked: Collected<Bool>) {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let client = SessionClient(hello: .sample, isOnThisMac: false)
        let asked = Collected<Bool>()

        client.connect(windowEnd) { greeted in
            asked.add(greeted)

            return loss
        }

        return (client, WirePeer(sessionEnd), SeenOutputs(client), asked)
    }

    /// Before the session's `hello`, the end of the bytes alone would say that no
    /// session is there, and a new one would be started at a launch. The program
    /// may have ended because the machine was not reached.
    @Test func silentEndBeforeTheSessionsHelloIsWhatTheJudgeSays() async {
        let reason = SessionLaunchError.hostNotReached(reason: "ssh: connect to host 192.0.2.1 port 22: Operation timed out")
        let made = clientWithAJudge(saying: .couldNotReach(reason))

        made.session.close()

        await waitUntil { made.seen.hasEnded }

        #expect(made.asked.all == [false])
        #expect(made.client.loss == .couldNotReach(reason))
        #expect(!made.client.isOnThisMac)
    }

    /// After it, the end of the bytes alone would say that the session ended.
    @Test func silentEndAfterTheSessionsHelloIsWhatTheJudgeSays() async {
        let made = clientWithAJudge(saying: .connectionLost)

        made.session.tell(.hello(.sample))
        made.session.tell(.output(.appPrinted(bytes("shown"))))

        await waitUntil { !made.seen.outputs.isEmpty }

        made.session.close()

        await waitUntil { made.seen.hasEnded }

        #expect(made.asked.all == [true])
        #expect(made.seen.outputs == [.appPrinted(bytes("shown"))])
        #expect(made.client.loss == .connectionLost)
    }

    /// A session that says why it ends the connection is taken at its word.
    @Test func judgeIsNotAskedWhenTheSessionSaidWhyItEndsTheConnection() async {
        let made = clientWithAJudge(saying: .connectionLost)

        made.session.tell(.hello(.sample))
        made.session.tell(.closed(.sessionTerminated))
        made.session.close()

        await waitUntil { made.seen.hasEnded }

        #expect(made.asked.all.isEmpty)
        #expect(made.client.loss == .sessionEnded)
    }

    /// A window that let go lost nothing, and waits for nobody's answer.
    @Test func judgeIsNotAskedWhenTheWindowLetGo() async {
        let made = clientWithAJudge(saying: .connectionLost)

        made.session.tell(.hello(.sample))

        await waitUntil { made.session.frameCount > 0 }

        made.client.close()

        await waitUntil { made.session.hasEnded }

        try? await Task.sleep(for: .milliseconds(50))

        #expect(made.asked.all.isEmpty)
        #expect(made.client.loss == nil)
    }

    /// Nor is it asked for a session that was lost already, for another reason.
    @Test func judgeIsNotAskedWhenTheSessionWasLostAlready() async {
        let made = clientWithAJudge(saying: .connectionLost)

        made.client.lose(.noAnswer)

        await waitUntil { made.seen.hasEnded && made.session.hasEnded }

        try? await Task.sleep(for: .milliseconds(50))

        #expect(made.asked.all.isEmpty)
        #expect(made.client.loss == .noAnswer)
    }

    /// Without a judge the end is read as that of a session on this Mac.
    @Test func silentEndWithoutAJudgeIsReadFromTheBytesAlone() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(transport: windowEnd, hello: .sample)
        let seen = SeenOutputs(client)

        session.close()

        await waitUntil { seen.hasEnded }

        #expect(client.loss == .unreachable)
        #expect(client.isOnThisMac)
    }

    // MARK: What a window needs of its session

    /// A window that leaves the choice of the shell to the session needs a session
    /// that can choose. One that does not name it is of an older program: the tab
    /// says so, and no shell was started.
    @Test func sessionThatLacksWhatTheWindowNeedsIsLostAsOneOfAnOlderProgram() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample, requiring: [WireFeature.hostShell])
        let seen = SeenOutputs(client)

        client.connect(windowEnd) { _ in .connectionLost }

        session.tell(.hello(.sample))
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(client.loss == .couldNotStart(.toolTooOld))
    }

    @Test func sessionThatNamesWhatTheWindowNeedsIsListenedTo() async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let session = WirePeer(sessionEnd)
        let client = SessionClient(hello: .sample, requiring: [WireFeature.hostShell])
        let seen = SeenOutputs(client)
        var hello = WireHello.sample

        hello.features = ["images", WireFeature.hostShell]
        client.connect(windowEnd)

        session.tell(.hello(hello))
        session.tell(.output(.appPrinted(bytes("read"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("read"))])
        #expect(client.loss == nil)

        client.close()
    }

    /// A window that says everything itself needs nothing of the session beyond
    /// the version, as before.
    @Test func windowThatNeedsNothingTakesASessionThatNamesNoFeature() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(WireHello(version: 1, minVersion: 1, features: [], emulator: "")))
        session.tell(.output(.appPrinted(bytes("read"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(client.loss == nil)
    }

    // MARK: Versions

    /// The outputs bring nothing for it: what the tab says is worded from the loss,
    /// by whoever shows the tab.
    @Test func sessionOfAnotherVersionEndsTheOutputsAndIsLostAsOne() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(WireHello(version: 3, minVersion: 2, features: [], emulator: "SwiftTerm")))
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(seen.hasEnded)
        #expect(session.hasEnded)
        #expect(client.loss == .otherVersion)
    }

    /// A session that itself finds the two apart says so with its end.
    @Test func sessionThatRefusesTheWindowsVersionIsLostAsOneOfAnotherVersion() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.tell(.closed(.versionMismatch(session: .sample, window: .sample)))

        await waitUntil { seen.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(client.loss == .otherVersion)
    }

    /// A newer session that still speaks this version is spoken to.
    @Test func newerSessionThatStillSpeaksThisVersionIsListenedTo() async {
        let seen = SeenOutputs(client)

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
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.send(frames)
        session.tell(.output(.appPrinted(bytes("never read"))))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(seen.hasEnded)
        #expect(try session.requests() == [.hello(.sample), .close])
        #expect(client.loss == .protocolError)
    }

    @Test func somethingBeforeTheSessionsHelloEndsTheConnection() async throws {
        let seen = SeenOutputs(client)

        session.tell(.output(.appPrinted(bytes("too early"))))
        session.tell(.hello(.sample))

        await waitUntil { seen.hasEnded && session.hasEnded }

        #expect(seen.outputs.isEmpty)
        #expect(try session.requests().last == .close)
    }

    /// What a newer session says that this build does not know is skipped.
    @Test func frameThatIsNotKnownIsSkipped() async {
        let seen = SeenOutputs(client)

        session.tell(.hello(.sample))
        session.send([controlFrame(#"{"type":"bell"}"#), WireFrame(channel: 9, kind: 0, payload: [1])])
        session.tell(.output(.appPrinted(bytes("next"))))

        await waitUntil { !seen.outputs.isEmpty }

        #expect(seen.outputs == [.appPrinted(bytes("next"))])
        #expect(!seen.hasEnded)
    }
}
