//
//  SessionConnectionState.swift
//  Hangar
//

import Synchronization

/// What a session's client and the listener that reads for it both know about their
/// connection: what the session last said the shell is to the system, whether the
/// window has let go, and why the session is gone when the window had not.
///
/// The client is on the main actor and the listener in an actor of its own, so this is
/// kept under a lock. A class, because the two share one.
nonisolated final class SessionConnectionState: Sendable {
    private struct Known {
        var processes: ShellProcesses?
        var windowLetGo = false
        var loss: SessionLoss?
    }

    private let known = Mutex(Known())

    /// What the session last said the shell is to the system. `nil` once the
    /// connection is over, however it ended.
    var processes: ShellProcesses? {
        known.withLock { $0.processes }
    }

    /// Whether the window has let go of the session.
    var windowLetGo: Bool {
        known.withLock { $0.windowLetGo }
    }

    /// Why the session is gone, once the connection ended without the window
    /// letting go. `nil` otherwise.
    var loss: SessionLoss? {
        known.withLock { $0.loss }
    }

    /// The session said what the shell is to the system now.
    func report(_ processes: ShellProcesses?) {
        known.withLock { known in
            // A session that is let go of or lost has no shell for the window.
            guard !known.windowLetGo, known.loss == nil else {
                return
            }

            known.processes = processes
        }
    }

    /// The window lets go. Whatever ends the connection from here on is no loss.
    func letGo() {
        known.withLock { known in
            known.windowLetGo = true
            known.processes = nil
        }
    }

    /// The connection is over, as the listener found it.
    ///
    /// - Parameter loss: Why, when it was not the window's doing as far as the
    ///   listener can tell.
    /// - Returns: The loss, unless the window had let go: then it is none.
    @discardableResult
    func connectionEnded(with loss: SessionLoss?) -> SessionLoss? {
        known.withLock { known in
            known.processes = nil

            guard !known.windowLetGo else {
                return nil
            }

            known.loss = loss

            return loss
        }
    }
}
