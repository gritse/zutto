//
//  StartDirectory.swift
//  Hangar
//

import Foundation

/// Decides where a restored shell starts.
nonisolated enum StartDirectory {
    /// The directory to start in: `saved` when it is still a folder, else `fallback`.
    ///
    /// A folder on a network volume or a removable disk can take a long time to answer,
    /// or never do. One that has not answered within `limit` counts as gone, so that it
    /// cannot hold up the launch.
    ///
    /// - Parameter isDirectory: Says whether a path is a folder. It may block.
    static func resolve(
        _ saved: String,
        fallback: String,
        limit: Duration = .seconds(1),
        isDirectory: @escaping @Sendable (String) -> Bool = StartDirectory.isDirectory
    ) async -> String {
        let (answers, continuation) = AsyncStream.makeStream(of: Bool.self)

        // Detached and not waited for: a check on a volume that does not answer cannot
        // be cancelled, and waiting for it is the very delay the limit is there to prevent.
        Task.detached {
            continuation.yield(isDirectory(saved))
        }

        Task {
            try? await Task.sleep(for: limit)

            continuation.yield(false)
        }

        // Whichever comes first decides: the check, or the limit running out.
        for await exists in answers {
            return exists ? saved : fallback
        }

        return fallback
    }

    static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false

        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
