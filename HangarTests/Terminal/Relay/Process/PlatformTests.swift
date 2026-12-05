//
//  PlatformTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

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
}
