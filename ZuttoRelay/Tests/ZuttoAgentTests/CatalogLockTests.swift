//
//  CatalogLockTests.swift
//  ZuttoTests
//

import Darwin
import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The catalog's lock, in a folder of the test's own: one holder at a time, and the
/// system lets it go with the holder's descriptor.
struct CatalogLockTests {
    private func lockPath(in folder: TemporaryFolder) -> String {
        CatalogPlace(folder: folder.url.path + "/Zutto/Catalog").lock
    }

    @Test func secondLockFailsWhileTheFirstIsHeld() throws {
        let folder = try TemporaryFolder()
        let path = lockPath(in: folder)
        let first = try CatalogLock.take(at: path)

        #expect(throws: CatalogLock.Failure.held) {
            try CatalogLock.take(at: path)
        }

        withExtendedLifetime(first) {}
    }

    @Test func lockIsFreeOnceItsHoldersDescriptorIsClosed() throws {
        let folder = try TemporaryFolder()
        let path = lockPath(in: folder)
        var first: CatalogLock? = try CatalogLock.take(at: path)

        #expect(first != nil)

        first = nil

        let second = try CatalogLock.take(at: path)

        #expect(second.descriptor >= 0)
    }

    /// An agent that hands the catalog over lets the lock go before it ends.
    @Test func releasedLockCanBeTakenAgainAndASecondReleaseDoesNothing() throws {
        let folder = try TemporaryFolder()
        let path = lockPath(in: folder)
        let first = try CatalogLock.take(at: path)

        first.release()
        first.release()

        let second = try CatalogLock.take(at: path)

        #expect(first.descriptor == -1)
        #expect(second.descriptor >= 0)
    }

    /// The folder is made when it is not there, and no program the agent starts
    /// inherits the lock.
    @Test func lockMakesItsFolderAndIsClosedOnExec() throws {
        let folder = try TemporaryFolder()
        let path = lockPath(in: folder)
        let lock = try CatalogLock.take(at: path)

        #expect(FileManager.default.fileExists(atPath: path))
        #expect(fcntl(lock.descriptor, F_GETFD) & FD_CLOEXEC != 0)
    }

    @Test func lockThatCannotBeOpenedSaysWhy() throws {
        let folder = try TemporaryFolder()
        let file = folder.url.path + "/file"

        try Data().write(to: URL(fileURLWithPath: file))

        #expect(throws: CatalogLock.Failure.cannotOpen(ENOTDIR)) {
            try CatalogLock.take(at: file + "/lock")
        }
    }
}
