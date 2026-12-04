//
//  SessionListenerTests.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar

/// The socket a session listens on, in a folder of the test's own: binding, the
/// connections that wait, and making the socket again when its file is gone. The test
/// is the window, and connects by hand.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
@Suite(.serialized)
@MainActor
struct SessionListenerTests {
    /// Whether the listener says, in time, that a connection may be waiting.
    private func isTold(by listener: SessionListener) async -> Bool {
        let told = Flag()

        Task {
            for await _ in listener.readable {
                told.raise()

                break
            }
        }

        await waitUntil { told.isRaised }

        return told.isRaised
    }

    private func closeAll(_ descriptors: [Int32]) {
        for descriptor in descriptors {
            close(descriptor)
        }
    }

    // MARK: Binding

    @Test func listenerBindsASocketThatOnlyThePersonCanUse() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        #expect(SocketByHand.isSocket(at: path))
        #expect(SocketByHand.mode(of: path).map { $0 & 0o777 } == 0o600)
    }

    @Test func pathThatDoesNotFitAnAddressIsRefusedBeforeAnythingIsMade() throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"
        let path = SocketByHand.path(of: SessionSocket.maxPathLength + 1, in: inside)

        #expect(throws: SessionSocketError.pathTooLong(104)) {
            _ = try SessionListener(path: path)
        }

        #expect(!FileManager.default.fileExists(atPath: inside))
    }

    /// A folder that is missing is made for the person alone, and one that others
    /// could look into is closed to them.
    @Test(arguments: [false, true])
    func folderIsThePersonsAlone(exists: Bool) throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"

        if exists {
            mkdir(inside, 0o755)
            chmod(inside, 0o755)
        }

        let listener = try SessionListener(path: inside + "/s")

        defer {
            listener.close()
        }

        #expect(SocketByHand.mode(of: inside) == S_IFDIR | 0o700)
    }

    /// A link is not a folder of the person's, wherever it leads.
    @Test func folderThatIsALinkIsRefused() throws {
        let folder = try TemporaryFolder()
        let real = folder.url.path + "/r"
        let link = folder.url.path + "/l"

        mkdir(real, 0o700)
        symlink(real, link)

        #expect(throws: SessionSocketError.folderNotOurs) {
            _ = try SessionListener(path: link + "/s")
        }
    }

    /// What a session that is gone left behind is replaced.
    @Test func socketNobodyListensOnIsReplaced() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"

        try SocketByHand.leaveStaleSocket(at: path)

        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        let window = try SessionSocket.connect(to: path)

        #expect(await isTold(by: listener))

        close(window)
    }

    /// A session that listens is left alone: the second finds the path in use, and
    /// the first goes on taking connections.
    @Test func socketASessionListensOnIsInUse() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let first = try SessionListener(path: path)

        defer {
            first.close()
        }

        #expect(throws: SessionSocketError.inUse) {
            _ = try SessionListener(path: path)
        }

        let window = try SessionSocket.connect(to: path)

        // The window's. The connection that asked whether anybody listens was gone
        // before it was accepted, and is not among them.
        let accepted = first.acceptWaiting()

        #expect(accepted.count == 1)

        closeAll(accepted)
        close(window)
    }

    // MARK: Accepting

    /// A connection that waits is told, and accepted where the caller says: its
    /// descriptor is closed when a program is started, and bytes travel both ways.
    @Test func connectionThatWaitsIsToldAndAccepted() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        #expect(listener.acceptWaiting().isEmpty)

        let window = try SessionSocket.connect(to: path)

        #expect(await isTold(by: listener))

        let accepted = listener.acceptWaiting()
        let session = try #require(accepted.first)

        #expect(accepted.count == 1)
        #expect(DescriptorPipes.isClosedOnExec(session))

        DescriptorPipes.write([1, 2, 3], to: window)
        DescriptorPipes.write([4, 5], to: session)

        #expect(await DescriptorPipes.read(3, from: session) == [1, 2, 3])
        #expect(await DescriptorPipes.read(2, from: window) == [4, 5])
        #expect(listener.acceptWaiting().isEmpty)

        close(session)
        close(window)
    }

    @Test func connectionsThatWaitTogetherAreAcceptedTogetherAndALaterOneAfterThem() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        let windows = try (0..<3).map { _ in try SessionSocket.connect(to: path) }

        #expect(await isTold(by: listener))

        let accepted = listener.acceptWaiting()

        #expect(accepted.count == 3)

        let later = try SessionSocket.connect(to: path)
        let acceptedLater = listener.acceptWaiting()

        #expect(acceptedLater.count == 1)

        closeAll(accepted + acceptedLater + windows + [later])
    }

    // MARK: A socket that is gone

    @Test func socketThatIsStillThereIsNotMadeAgain() throws {
        let folder = try TemporaryFolder()
        let listener = try SessionListener(path: folder.url.path + "/s")

        defer {
            listener.close()
        }

        #expect(!listener.restoreIfLost())
    }

    /// The file is deleted under a session that runs: a connection that is open goes
    /// on, nobody new finds the session, and the socket is made again when it looks.
    @Test func socketWhoseFileIsGoneIsMadeAgainAndOpenConnectionsStay() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let log = LogLines()
        let listener = try SessionListener(path: path, log: log.log)

        defer {
            listener.close()
        }

        let window = try SessionSocket.connect(to: path)
        let session = try #require(listener.acceptWaiting().first)

        unlink(path)

        #expect(throws: SessionSocketError.noSession(errno: ENOENT)) {
            _ = try SessionSocket.connect(to: path)
        }

        #expect(listener.restoreIfLost())
        #expect(SocketByHand.isSocket(at: path))
        #expect(log.contains("is made again"))

        DescriptorPipes.write([7], to: window)

        #expect(await DescriptorPipes.read(1, from: session) == [7])

        let second = try SessionSocket.connect(to: path)

        #expect(await isTold(by: listener))
        #expect(listener.acceptWaiting().count == 1)
        #expect(!listener.restoreIfLost())

        closeAll([window, session, second])
    }

    @Test func socketWhoseFolderIsGoneIsMadeAgainWithItsFolder() throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"
        let path = inside + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        try FileManager.default.removeItem(atPath: inside)

        #expect(listener.restoreIfLost())
        #expect(SocketByHand.mode(of: inside) == S_IFDIR | 0o700)

        let window = try SessionSocket.connect(to: path)

        #expect(listener.acceptWaiting().count == 1)

        close(window)
    }

    /// Another file at the path is not the listener's socket: it is replaced.
    @Test func otherFileAtThePathIsReplaced() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        unlink(path)
        try SocketByHand.leaveStaleSocket(at: path)

        #expect(listener.restoreIfLost())

        let window = try SessionSocket.connect(to: path)

        #expect(listener.acceptWaiting().count == 1)

        close(window)
    }

    // MARK: Closing

    @Test func closingRemovesTheSocketAndEndsWhatIsTold() async throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        listener.close()

        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(listener.acceptWaiting().isEmpty)
        #expect(!listener.restoreIfLost())

        for await _ in listener.readable {
            Issue.record("A listener that was closed said that a connection waits")
        }

        listener.close()
    }

    /// A listener removes only its own socket: one whose file was deleted, and which
    /// another session then bound again, leaves that session's socket alone.
    @Test func closingLeavesASocketThatIsNotItsOwn() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let first = try SessionListener(path: path)

        unlink(path)

        let second = try SessionListener(path: path)

        first.close()

        #expect(SocketByHand.isSocket(at: path))

        second.close()

        #expect(!FileManager.default.fileExists(atPath: path))
    }
}
