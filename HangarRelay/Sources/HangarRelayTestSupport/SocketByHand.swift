//
//  SocketByHand.swift
//  HangarTests
//

import Foundation
@testable import HangarRelay

/// What a test does to a session's socket by hand.
nonisolated enum SocketByHand {
    /// Leaves at the path what a session that is gone leaves behind: the file of a
    /// socket nobody listens on.
    static func leaveStaleSocket(at path: String) throws {
        let address = try SessionSocket.address(for: path)
        let descriptor = try SessionSocket.make()

        defer {
            close(descriptor)
        }

        let isBound = SessionSocket.withAddress(address) { address, length in
            bind(descriptor, address, length) == 0
        }

        guard isBound else {
            throw SessionSocketError.failed(call: "bind", errno: errno)
        }
    }

    /// A path of exactly this many bytes, inside a folder.
    static func path(of length: Int, in folder: String) -> String {
        folder + "/" + String(repeating: "s", count: length - folder.utf8.count - 1)
    }

    /// What kind of file is at the path and who may do what with it, or `nil` when
    /// nothing is there.
    static func mode(of path: String) -> mode_t? {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return nil
        }

        return status.st_mode
    }

    /// Which file is at the path, as the system tells files apart, or `nil` when
    /// nothing is there. A file that got another name is still the same one.
    static func file(at path: String) -> [UInt64]? {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return nil
        }

        return [UInt64(truncatingIfNeeded: status.st_dev), UInt64(truncatingIfNeeded: status.st_ino)]
    }

    /// Whether a socket's file is at the path.
    static func isSocket(at path: String) -> Bool {
        guard let mode = mode(of: path) else {
            return false
        }

        return mode & S_IFMT == S_IFSOCK
    }
}
