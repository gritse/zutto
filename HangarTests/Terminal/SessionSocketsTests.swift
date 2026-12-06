//
//  SessionSocketsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Where the sockets of sessions are: a folder for each build, in the user's
/// temporary folder, and no path longer than an address holds.
struct SessionSocketsTests {
    private static let session = SessionID(build: .debug, uuid: UUID(uuidString: "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")!)

    @Test func socketIsNamedByItsSessionInTheFolderOfItsBuild() {
        let sockets = SessionSockets(base: "/var/folders/x3/abc/T/")

        #expect(sockets.path(of: Self.session) == "/var/folders/x3/abc/T/hangar-debug/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")
        #expect(sockets.path(of: SessionID(build: .release, uuid: Self.session.uuid))
            == "/var/folders/x3/abc/T/hangar/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")
    }

    @Test func baseIsAFolderWithOrWithoutItsLastSlash() {
        #expect(SessionSockets(base: "/tmp/base") == SessionSockets(base: "/tmp/base/"))
        #expect(SessionSockets(base: "/tmp/base").path(of: Self.session).hasPrefix("/tmp/base/hangar-debug/"))
    }

    /// The user's temporary folder as the system names it: not resolved, which
    /// would make every path eight bytes longer.
    @Test func userTemporaryFolderIsTheSystemsAndNotResolved() {
        let folder = SessionSockets.userTemporaryFolder

        #expect(folder.hasSuffix("/"))
        #expect(!folder.hasPrefix("/private/"))
        #expect(FileManager.default.fileExists(atPath: folder))
        #expect(SessionSockets().base == folder)
    }

    /// A session that is asked for by name on a Mac is where a release build keeps
    /// its sessions: the session side says where, and the two must not drift apart.
    @Test func folderOfNamedSessionsIsTheReleaseBuilds() {
        #expect(SessionSockets().base + SessionBuild.release.folder == SessionFolder.usual)
    }

    /// The folder the tests keep their sockets in is written twice: where the
    /// session side's tests have it, which build without the app, and as the folder
    /// of the tests' build, where the launcher puts its sessions. They are one.
    @MainActor
    @Test func folderOfTheTestsIsTheTestsBuilds() {
        #expect(SessionSockets().base + SessionBuild.tests.folder == SystemByHand.testsFolder)
        #expect(SessionSandbox.folder == SystemByHand.testsFolder)
    }

    /// With the temporary folder a user has on this Mac, the path of a socket fits
    /// an address, for every build: also for the one with the longest folder name.
    @Test(arguments: SessionBuild.allCases)
    func everyPathFitsAnAddress(build: SessionBuild) throws {
        let path = SessionSockets().path(of: SessionID(build: build, uuid: UUID()))

        #expect(path.utf8.count <= SessionSocket.maxPathLength, "\(path) is \(path.utf8.count) bytes long")
        #expect(throws: Never.self) {
            _ = try SessionSocket.address(for: path)
        }
    }

    /// The 49 bytes of a user's temporary folder on macOS leave room: the longest
    /// path is 98 bytes.
    @Test func longestPathWithTheUsualTemporaryFolderIs98Bytes() {
        let usual = "/var/folders/x3/8ck3h6js681b24d0_tw_p5dc0000gn/T/"
        let lengths = SessionBuild.allCases.map { SessionSockets(base: usual).path(of: SessionID(build: $0, uuid: UUID())).utf8.count }

        #expect(usual.utf8.count == 49)
        #expect(lengths.max() == 98)
    }
}
