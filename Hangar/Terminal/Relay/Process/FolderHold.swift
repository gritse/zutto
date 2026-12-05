//
//  FolderHold.swift
//  Hangar
//

/// What keeps the system's cleaner of temporary files from the folder a session's
/// socket is in, for as long as this is held: a descriptor that holds a lock on the
/// folder (`Platform.holdAgainstCleaners`), and is closed when the hold is let go of.
///
/// A listener keeps one beside its socket, and lets go of it with the socket. It is an
/// object of its own so that a listener that is only dropped lets go of it too.
nonisolated final class FolderHold: Sendable {
    private let descriptor: Int32

    /// Holds a folder, or returns `nil` where nothing can: the system needs no hold,
    /// or the folder could not be opened or locked.
    init?(on folder: String) {
        guard let descriptor = Platform.holdAgainstCleaners(folder) else {
            return nil
        }

        self.descriptor = descriptor
    }

    deinit {
        Platform.close(descriptor)
    }
}
