//
//  TemporaryFolder.swift
//  HangarTests
//

import Foundation

/// A folder of its own for one test, inside the system's temporary folder. It is there
/// from the moment it is created, and is removed, with everything in it, when the test
/// that holds it ends. It is the user's alone, as a folder has to be for a session to
/// put its socket in it.
final class TemporaryFolder {
    let url: URL

    convenience init() throws {
        try self.init(at: FileManager.default.temporaryDirectory.appending(path: "HangarTests-\(UUID().uuidString)"))
    }

    /// One with a short path, in `/tmp`, for the sockets of sessions, whose paths
    /// have a hundred bytes at most: the system's temporary folder leaves too few
    /// for a folder of a test's own and a session's name in it.
    static func short() throws -> TemporaryFolder {
        try TemporaryFolder(at: URL(fileURLWithPath: "/tmp/hangar-\(UUID().uuidString.prefix(8))"))
    }

    private init(at url: URL) throws {
        self.url = url

        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
