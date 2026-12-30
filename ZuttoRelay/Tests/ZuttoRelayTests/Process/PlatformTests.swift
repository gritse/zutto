//
//  PlatformTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What macOS and Linux do in their own ways, asked through `Platform`: the answers
/// have to be the same on both. The sockets are in a folder of the test's own.
@MainActor
struct PlatformTests {
    // MARK: Naming a socket

    @Test func nameThatIsFreeIsGivenAndTheOldOneIsGone() throws {
        let folder = try TemporaryFolder()
        let temporary = folder.url.path + "/.t"
        let path = folder.url.path + "/s"

        try SocketByHand.leaveStaleSocket(at: temporary)

        let file = try #require(SocketByHand.file(at: temporary))

        #expect(Platform.name(temporary, asUnused: path) == nil)
        #expect(SocketByHand.file(at: path) == file)
        #expect(SocketByHand.file(at: temporary) == nil)
    }

    /// Naming replaces nothing: what has the name keeps it, and the system says that
    /// the name is taken. The other name is left for whoever asked to remove.
    @Test func nameThatIsTakenIsRefusedAndWhatHasItStays() throws {
        let folder = try TemporaryFolder()
        let temporary = folder.url.path + "/.t"
        let path = folder.url.path + "/s"

        try SocketByHand.leaveStaleSocket(at: path)
        try SocketByHand.leaveStaleSocket(at: temporary)

        let file = try #require(SocketByHand.file(at: path))

        #expect(Platform.name(temporary, asUnused: path) == EEXIST)
        #expect(SocketByHand.file(at: path) == file)
        #expect(SocketByHand.isSocket(at: temporary))
    }

    // MARK: Writing to a connection that is gone

    /// A window connects, says something, and is gone by the time the session gets
    /// to it: the connection was accepted, and the session then answers into one
    /// nobody reads. That must end no process, also one that does not ignore
    /// SIGPIPE, as the app does not. On macOS a socket is made safe when it is
    /// made, and an accepted connection has that from the socket that listens: a
    /// connection whose other end is closed already cannot be made safe any more.
    @Test func connectionWhoseOtherEndClosedBeforeItWasServedIsWrittenToWithoutASignal() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        let window = try SessionSocket.connect(to: path)

        #expect(SystemByHand.isSafeFromSIGPIPE(window))

        DescriptorPipes.write([UInt8(ascii: "x")], to: window)

        let taken = listener.acceptWaiting()

        #expect(taken.count == 1)

        // The window goes between the accepting and the serving.
        close(window)

        for descriptor in taken {
            #expect(SystemByHand.isSafeFromSIGPIPE(descriptor))

            // What a session does with it: the transport writes, finds nobody
            // reading, and gives the connection up. The test is still here then.
            let transport = try #require(DescriptorTransport(socket: descriptor))

            transport.send(Array("an answer nobody reads".utf8))
            await transport.drained()
            transport.close()
        }
    }

    // MARK: Whether something listens

    /// Whoever asks whether a session listens takes it from nobody: the session
    /// has no connection to serve afterwards, however the system was asked.
    @Test func askingWhetherSomethingListensLeavesTheListenerNothingToServe() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        #expect(throws: Never.self) {
            try Platform.checkSomethingListens(at: path)
        }

        // What a connection would need to be noticed.
        try await Task.sleep(for: .milliseconds(50))

        #expect(listener.acceptWaiting().isEmpty)
    }

    @Test func nothingListensWhereNothingIs() throws {
        let folder = try TemporaryFolder()

        #expect(throws: SessionSocketError.noSession(errno: ENOENT)) {
            try Platform.checkSomethingListens(at: folder.url.path + "/s")
        }
    }

    @Test func nothingListensOnWhatASessionThatIsGoneLeftBehind() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"

        try SocketByHand.leaveStaleSocket(at: path)

        #expect(throws: SessionSocketError.noSession(errno: ECONNREFUSED)) {
            try Platform.checkSomethingListens(at: path)
        }
    }

    // MARK: The peer of a connection

    @Test func peerOfAConnectionInsideThisProcessIsThisProcess() {
        let (first, second) = DescriptorPipes.socketPair()

        defer {
            close(first)
            close(second)
        }

        #expect(Platform.peer(of: first) == SessionPeer(pid: getpid(), uid: getuid()))
    }

    /// Whoever only asks whether a session listens connects and closes at once. Of
    /// such a connection nobody is named, on either system, so a session does not
    /// serve it, and it takes the session from no window.
    @Test func peerThatClosedWithoutAWordIsNobody() {
        let (first, second) = DescriptorPipes.socketPair()

        defer {
            close(first)
        }

        close(second)

        #expect(Platform.peer(of: first) == nil)
    }

    @Test func descriptorThatIsNoSocketHasNoPeer() {
        let pipe = DescriptorPipes.pipe()

        defer {
            close(pipe.reading)
            close(pipe.writing)
        }

        #expect(Platform.peer(of: pipe.reading) == nil)
    }

    // MARK: When a process started

    @Test func birthOfThisProcessIsThisUsersAndStaysTheSame() throws {
        let birth = try #require(Platform.birth(of: getpid()))

        #expect(birth.uid == getuid())
        #expect(Platform.birth(of: getpid()) == birth)
    }

    @Test func processThatIsNotThereHasNoBirth() {
        #expect(Platform.birth(of: -1) == nil)
    }

    // MARK: The wall clock

    /// The unit is what is tested: milliseconds since 1970, as Foundation counts the
    /// seconds, and not seconds or microseconds, which are a thousand times off.
    @Test func wallClockSaysMillisecondsSince1970() throws {
        let before = Int(Date().timeIntervalSince1970 * 1000)
        let now = try #require(Platform.wallClockMilliseconds())

        #expect(abs(now - before) < 3_600_000)
    }

    /// Neither end goes to a program that is started meanwhile: whoever reads the pipe would
    /// wait for that program's end.
    @Test func pipeIsKeptFromProgramsThatAreStarted() throws {
        var ends: [Int32] = [-1, -1]

        #expect(Platform.pipe(&ends))

        for end in ends {
            #expect(fcntl(end, F_GETFD) & FD_CLOEXEC != 0)
            Platform.close(end)
        }
    }
}
