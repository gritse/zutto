//
//  SessionConnectionState.swift
//  Zutto
//

import Synchronization
import ZuttoProtocol

/// What a session's client and the listener that reads for it both know about their
/// connection, which is in one of three phases: open, let go of by the window, or lost,
/// and whether the session said `hello` on it.
///
/// ```
/// open ──► letGo        the window let go: no end of the connection is a loss
///   └────► lost ──► letGo
/// ```
///
/// The client is on the main actor and the listener in an actor of its own, so this is
/// kept under a lock. A class, because the two share one.
nonisolated final class SessionConnectionState: Sendable {
    /// Where the connection is.
    enum Phase: Equatable, Sendable {
        /// The window speaks to its session, which last said the shell is this to
        /// the system. `nil` while no shell runs.
        case open(ShellProcesses?)

        /// The window let go of the session. Whatever ends the connection now, or
        /// ended it before, the window has lost nothing.
        case letGo

        /// The connection ended and the window had not let go: the session is gone,
        /// for this reason.
        case lost(SessionLoss)
    }

    private let current = Mutex(Phase.open(nil))

    /// Whether the session said `hello`.
    private let greeted = Mutex(false)

    /// Whether the session said `hello`: a session was there to speak to. It stays
    /// so whatever became of the connection afterwards.
    var hasSessionHello: Bool {
        greeted.withLock { $0 }
    }

    /// The session said `hello`.
    func sessionSaidHello() {
        greeted.withLock { $0 = true }
    }

    /// Whether this app told the session to end.
    private let toldToEnd = Mutex(false)

    /// Whether this app itself told the session to end, by its process. The end of
    /// the connection that follows is what was asked for, and no failure: the log
    /// says it as something that merely happened.
    var wasToldToEnd: Bool {
        toldToEnd.withLock { $0 }
    }

    /// This app told the session to end.
    func sessionWasToldToEnd() {
        toldToEnd.withLock { $0 = true }
    }

    var phase: Phase {
        current.withLock { $0 }
    }

    /// Whether the window still speaks to its session: it has neither let go nor
    /// lost it. Only then can the end of the connection be a loss.
    var isOpen: Bool {
        guard case .open = phase else {
            return false
        }

        return true
    }

    /// What the session last said the shell is to the system. `nil` once the
    /// connection is over, however it ended.
    var processes: ShellProcesses? {
        guard case .open(let processes) = phase else {
            return nil
        }

        return processes
    }

    /// Why the session is gone, once the connection ended without the window letting
    /// go. `nil` otherwise: while the connection is open, and once the window let go.
    var loss: SessionLoss? {
        guard case .lost(let loss) = phase else {
            return nil
        }

        return loss
    }

    /// The session said what the shell is to the system now. A session that is let go
    /// of or lost has no shell for the window, and what is still on its way is dropped.
    func report(_ processes: ShellProcesses?) {
        current.withLock { phase in
            guard case .open = phase else {
                return
            }

            phase = .open(processes)
        }
    }

    /// The window lets go, of a session it has or of one it had lost.
    func letGo() {
        current.withLock { $0 = .letGo }
    }

    /// The connection is over, and whoever read it did not end it by letting go. The
    /// listener calls this once, and it alone decides whether that is a loss: only
    /// here is it known whether the window had let go by then.
    ///
    /// - Parameter loss: Why the session is gone, if it is a loss.
    /// - Returns: The loss, or `nil` when the window had let go.
    func connectionEnded(with loss: SessionLoss) -> SessionLoss? {
        current.withLock { phase in
            switch phase {
            case .open:
                phase = .lost(loss)

                return loss

            case .letGo:
                return nil

            case .lost(let earlier):
                return earlier
            }
        }
    }
}
