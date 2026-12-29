//
//  SessionAttachmentPhase.swift
//  Zutto
//

/// Where a tab is with its session and its terminal view.
///
/// ```
/// unattached ──► rejoining ──► attached ◄──► detached
///     │           ▲  │             │
///     │           │  ▼             │
///     │       reconnecting ◄───────┘ (on another machine, its connection gone; back
///     │             │                 when the machine was there all along)
///     │             │
///     └─────────────┴──► lost (also from the others)
/// ```
///
/// Where the tab is has two sides, its connection and its view, and `reconnecting`
/// is the one that keeps them apart: its connection is gone, and its view stays.
///
/// The state follows what the tab's session reports, and not what the person asked
/// for: a view goes, and a fresh one takes over, at a place the session marks.
public nonisolated enum SessionAttachmentPhase: Equatable, Sendable {
    /// The tab is on its way to its session and has no view of it yet: it connects,
    /// or waits for the session's holder to be started first, and its first view is
    /// painted by the session.
    case rejoining

    /// A tab of a catalog that is not connected to its session yet: it is, once it is
    /// shown. Its session runs in the agent's holder meanwhile.
    case unattached

    /// The tab has a terminal view, which shows what its session's shell prints.
    case attached

    /// The tab is connected and has no terminal view now, as the person took it off.
    /// Its shell runs on, and what it prints is kept by the session until a view is
    /// attached again. Only an app that takes views off uses it.
    case detached

    /// A tab on another machine whose connection to its session went on the way, with
    /// nothing said of the session, or whose machine is not reached any more or is
    /// suspected not to be: the session is taken to run on, and nothing is ended. It
    /// keeps its last screen when it had one (`hasView`) and takes no typing, until it
    /// attaches again, painted anew, once its machine is reached, or goes on as it was
    /// when that was there all along; a tab that keeps failing to attach
    /// while its machine is reached is `lost` after a limited number of tries.
    case reconnecting(hasView: Bool)

    /// The tab's session is gone, or cannot be spoken to, for this reason. The tab
    /// says so, and stays open.
    case lost(SessionLoss)

    /// Why the tab's session is gone, or `nil` while it is not.
    public var loss: SessionLoss? {
        guard case .lost(let loss) = self else {
            return nil
        }

        return loss
    }

    /// Whether the tab waits for its machine to be reached again.
    public var isReconnecting: Bool {
        if case .reconnecting = self {
            return true
        }

        return false
    }
}
