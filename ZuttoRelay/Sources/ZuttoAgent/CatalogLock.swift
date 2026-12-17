//
//  CatalogLock.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The lock that the agent that keeps a catalog holds for as long as it runs: an
/// exclusive `flock` on the file `lock` beside the catalog (`CatalogPlace`). There is
/// never a stale lock: the system lets it go when the descriptor is closed, also when
/// the process ends in any way. The descriptor is closed on `exec`, so no holder the
/// agent starts keeps it.
///
/// A lock that another process holds is not waited for: whoever finds it held asks
/// the agent on the socket instead. An agent that hands the catalog over releases
/// the lock before it answers `retire`, so that the newer one can take it at once.
nonisolated final class CatalogLock {
    /// Why the lock was not taken.
    nonisolated enum Failure: Error, Equatable {
        /// Another descriptor holds it.
        case held

        /// The file could not be made or opened, with the system's error.
        case cannotOpen(Int32)

        /// The file was opened, and `flock` failed for another reason than that the
        /// lock is held, with the system's error.
        case cannotLock(Int32)

        /// Why, in words, with the lock's path.
        func reason(at path: String) -> String {
            switch self {
            case .held:
                "the catalog's lock \(path) is held by another agent"

            case .cannotOpen(let error):
                "the catalog's lock \(path) cannot be opened: \(String(cString: strerror(error)))"

            case .cannotLock(let error):
                "the catalog's lock \(path) cannot be taken: \(String(cString: strerror(error)))"
            }
        }
    }

    /// The open file the lock is on, or -1 once it was released.
    private(set) var descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    /// Takes the lock at a path, making its folder when it is not there, or says
    /// why it cannot.
    static func take(at path: String) throws(Failure) -> CatalogLock {
        let folder = (path as NSString).deletingLastPathComponent

        try? FileManager.default.createDirectory(
            atPath: folder,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)

        guard descriptor >= 0 else {
            throw .cannotOpen(errno)
        }

        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let error = errno

            close(descriptor)

            throw error == EWOULDBLOCK ? .held : .cannotLock(error)
        }

        return CatalogLock(descriptor: descriptor)
    }

    /// Lets the lock go, by closing its descriptor. A second time does nothing.
    func release() {
        guard descriptor >= 0 else {
            return
        }

        close(descriptor)
        descriptor = -1
    }

    deinit {
        release()
    }
}
