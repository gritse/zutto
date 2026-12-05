//
//  DescriptorFlags.swift
//  Hangar
//

import Foundation

/// What is set on a file descriptor before the session protocol travels over it.
public nonisolated enum DescriptorFlags {
    /// Reading and writing return at once when there is nothing to read or no room to
    /// write, and do not wait.
    ///
    /// - Returns: Whether it was set.
    @discardableResult
    static func setNonBlocking(_ descriptor: Int32) -> Bool {
        let flags = fcntl(descriptor, F_GETFL)

        guard flags >= 0 else {
            return false
        }

        return fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0
    }

    /// A program that is started from this process does not get the descriptor.
    ///
    /// - Returns: Whether it was set.
    @discardableResult
    public static func setCloseOnExec(_ descriptor: Int32) -> Bool {
        let flags = fcntl(descriptor, F_GETFD)

        guard flags >= 0 else {
            return false
        }

        return fcntl(descriptor, F_SETFD, flags | FD_CLOEXEC) >= 0
    }

    /// Writing to the descriptor once nobody reads at its other end fails with an
    /// error, and sends this process no SIGPIPE, which would end it. macOS sets
    /// that on the descriptor. Linux cannot, and has the whole process ignore the
    /// signal from here on (`Platform`).
    ///
    /// - Returns: Whether it was set.
    @discardableResult
    static func setNoSigPipe(_ descriptor: Int32) -> Bool {
        Platform.keepWritesFromRaisingSIGPIPE(descriptor)
    }
}
