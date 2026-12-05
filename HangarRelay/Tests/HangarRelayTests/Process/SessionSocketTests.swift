//
//  SessionSocketTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A session's socket as both ends need it: its address, connecting, and who is at
/// the other end. The sockets are in a folder of the test's own.
@MainActor
struct SessionSocketTests {
    // MARK: The address

    @Test func pathOfTheLongestLengthFitsAnAddress() throws {
        let path = SocketByHand.path(of: SessionSocket.maxPathLength, in: "/tmp")
        var address = try SessionSocket.address(for: path)

        let written = withUnsafeBytes(of: &address.sun_path) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }

        #expect(SessionSocket.maxPathLength == SystemByHand.longestSocketPath)
        #expect(written == path)
        #expect(address.sun_family == sa_family_t(AF_UNIX))
    }

    @Test func pathOneByteLongerDoesNotFit() {
        let path = SocketByHand.path(of: SessionSocket.maxPathLength + 1, in: "/tmp")

        #expect(throws: SessionSocketError.pathTooLong(SystemByHand.longestSocketPath + 1)) {
            _ = try SessionSocket.address(for: path)
        }

        #expect(throws: SessionSocketError.pathTooLong(SystemByHand.longestSocketPath + 1)) {
            _ = try SessionSocket.connect(to: path)
        }
    }

    /// The length is counted in bytes, as the address holds them, and not in characters.
    @Test func lengthIsCountedInBytes() {
        let path = "/tmp/" + String(repeating: "é", count: 52)

        #expect(path.count == 57)
        #expect(throws: SessionSocketError.pathTooLong(109)) {
            _ = try SessionSocket.address(for: path)
        }
    }

    /// The folder of a socket is asked of the path alone, as the system reads
    /// paths: a slash at the end, or two in a row, name nothing.
    @Test(arguments: [
        ("/tmp/hangar/s", "/tmp/hangar"),
        ("/tmp/hangar//s/", "/tmp/hangar"),
        ("/s", "/"),
        ("/", "/"),
        ("hangar/s", "hangar"),
        ("s", ""),
    ])
    func folderOfASocketIsItsPathWithoutTheLastPart(_ path: String, _ folder: String) {
        #expect(SessionSocket.folder(of: path) == folder)
    }

    // MARK: Connecting

    /// A session that accepts nothing, as one that is stopped, fills the queue of
    /// connections that wait for it. The next connection does not wait with them:
    /// it fails at once, in the way of the system (`Platform.connect`).
    @Test func connectingToAListenerWhoseQueueIsFullFailsAndDoesNotWait() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)
        var waiting: [Int32] = []
        var failure: SessionSocketError?

        defer {
            waiting.forEach { close($0) }
            listener.close()
        }

        // More than any queue of this listener's holds.
        for _ in 0..<64 where failure == nil {
            do throws(SessionSocketError) {
                waiting.append(try SessionSocket.connect(to: path))
            } catch {
                failure = error
            }
        }

        #expect(failure == SystemByHand.errorOfAFullQueue)
        #expect(!waiting.isEmpty)
    }

    @Test func nothingAtThePathIsNoSession() throws {
        let folder = try TemporaryFolder()

        #expect(throws: SessionSocketError.noSession(errno: ENOENT)) {
            _ = try SessionSocket.connect(to: folder.url.path + "/s")
        }
    }

    /// The file of a socket nobody listens on any more, as a session that was killed
    /// leaves it, is no session either.
    @Test func socketNobodyListensOnIsNoSession() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"

        try SocketByHand.leaveStaleSocket(at: path)

        #expect(SocketByHand.isSocket(at: path))
        #expect(throws: SessionSocketError.noSession(errno: ECONNREFUSED)) {
            _ = try SessionSocket.connect(to: path)
        }
    }

    /// A file that is no socket has no session behind it either.
    @Test func fileThatIsNoSocketIsNoSession() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"

        #expect(FileManager.default.createFile(atPath: path, contents: nil))

        do {
            _ = try SessionSocket.connect(to: path)

            Issue.record("A file that is no socket was connected to")
        } catch SessionSocketError.noSession(let code) {
            #expect(code == ENOTSOCK || code == ECONNREFUSED)
        }
    }

    /// A connection is closed when a program is started, and names the process at its
    /// other end: here the test's own, on both ends.
    @Test func connectionNamesTheProcessAtItsOtherEnd() throws {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let listener = try SessionListener(path: path)

        defer {
            listener.close()
        }

        let window = try SessionSocket.connect(to: path)

        defer {
            close(window)
        }

        let ours = SessionPeer(pid: getpid(), uid: getuid())

        #expect(DescriptorPipes.isClosedOnExec(window))
        #expect(SessionSocket.peer(of: window) == ours)

        let accepted = listener.acceptWaiting()

        #expect(accepted.count == 1)
        #expect(accepted.first.flatMap(SessionSocket.peer(of:)) == ours)

        for descriptor in accepted {
            close(descriptor)
        }
    }

    @Test func descriptorThatIsNoSocketHasNoPeer() {
        let pipe = DescriptorPipes.pipe()

        defer {
            close(pipe.reading)
            close(pipe.writing)
        }

        #expect(SessionSocket.peer(of: pipe.reading) == nil)
    }
}
