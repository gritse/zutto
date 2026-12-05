//
//  SessionListenerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

        #expect(throws: SessionSocketError.pathTooLong(SystemByHand.longestSocketPath + 1)) {
            _ = try SessionListener(path: path)
        }

        #expect(!FileManager.default.fileExists(atPath: inside))
    }

    /// A folder that is missing is made for the person alone.
    @Test func folderThatIsMissingIsMadeForThePersonAlone() throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"
        let listener = try SessionListener(path: inside + "/s")

        defer {
            listener.close()
        }

        #expect(SocketByHand.mode(of: inside) == S_IFDIR | 0o700)
    }

    /// A folder that is there and that others could use is refused, and left as it
    /// is: a session is not what changes the mode of a folder it did not make.
    @Test(arguments: [mode_t(0o755), 0o750, 0o701, 0o770])
    func folderThatOthersCanUseIsRefusedAndNotChanged(mode: mode_t) throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"

        mkdir(inside, mode)
        chmod(inside, mode)

        #expect(throws: SessionSocketError.folderOpenToOthers) {
            _ = try SessionListener(path: inside + "/s")
        }

        #expect(SocketByHand.mode(of: inside) == S_IFDIR | mode)
        #expect(!FileManager.default.fileExists(atPath: inside + "/s"))
        #expect(SessionSocketError.folderOpenToOthers.message.contains("left as it is"))
    }

    @Test func folderThatIsThePersonsAloneAlreadyIsUsed() throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"

        mkdir(inside, 0o700)

        let listener = try SessionListener(path: inside + "/s")

        defer {
            listener.close()
        }

        #expect(SocketByHand.isSocket(at: inside + "/s"))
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

    /// A file at the path that is no socket has nobody listening either, and is
    /// replaced.
    @Test func fileThatIsNoSocketIsReplaced() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"

        #expect(FileManager.default.createFile(atPath: path, contents: Data("left over".utf8)))
        #expect(throws: SessionSocketError.self) {
            _ = try SessionSocket.connect(to: path)
        }

        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        #expect(SocketByHand.isSocket(at: path))
    }

    /// The socket is bound under another name and given its own once it listens, so
    /// that nobody finds a socket that still refuses. Nothing of that other name is
    /// left, also after the socket was made a second time.
    @Test func nothingButTheSocketIsLeftInItsFolder() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["s"])

        unlink(path)

        #expect(listener.restoreIfLost())
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["s"])

        let window = try SessionSocket.connect(to: path)

        #expect(listener.acceptWaiting().count == 1)

        close(window)
    }

    /// Two sessions are started for one path at the same moment: each found the path
    /// free, and each has a socket that listens under a name of its own. The one
    /// that gives its socket the path's name second finds the name taken, and leaves
    /// it: taking it would hide a session that listens. Nothing of its try is left.
    @Test func socketIsNotPutWhereAnotherOneCameToBeMeanwhile() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let temporary = folder.url.path + "/.t"
        let first = try SessionListener(path: path)

        defer {
            first.close()
        }

        try SocketByHand.leaveStaleSocket(at: temporary)

        #expect(throws: SessionSocketError.inUse) {
            try SessionListener.put(temporary, at: path)
        }

        #expect(!FileManager.default.fileExists(atPath: temporary))

        // The first session is still the one at the path.
        let window = try SessionSocket.connect(to: path)

        #expect(first.acceptWaiting().count == 1)
        #expect(!first.restoreIfLost())

        close(window)
    }

    @Test func socketIsPutAtAPathNothingIsAt() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let temporary = folder.url.path + "/.t"

        try SocketByHand.leaveStaleSocket(at: temporary)
        try SessionListener.put(temporary, at: path)

        #expect(SocketByHand.isSocket(at: path))
        #expect(!FileManager.default.fileExists(atPath: temporary))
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

    /// The folder is gone and comes back as one that others can use, which a session
    /// does not put its socket in. The session looks every half minute for as long
    /// as it has no window: it says once that its socket cannot be made again, and
    /// makes it again when the folder is the person's alone.
    @Test func socketThatCannotBeMadeAgainIsSaidOnceUntilItCan() throws {
        let folder = try TemporaryFolder()
        let inside = folder.url.path + "/in"
        let path = inside + "/s"
        let log = LogLines()
        let listener = try SessionListener(path: path, log: log.log)

        defer {
            listener.close()
        }

        try FileManager.default.removeItem(atPath: inside)
        mkdir(inside, 0o755)
        chmod(inside, 0o755)

        #expect(!listener.restoreIfLost())
        #expect(!listener.restoreIfLost())
        #expect(!listener.restoreIfLost())
        #expect(log.errors.count == 1)
        #expect(log.hasError("could not be made again"))

        chmod(inside, 0o700)

        #expect(listener.restoreIfLost())
        #expect(log.errors.count == 1)
        #expect(SocketByHand.isSocket(at: path))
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
