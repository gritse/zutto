//
//  TabRelayPhase.swift
//  Zutto
//

/// Where a tab on the relay is with its session and its terminal view.
///
/// ```
/// unattached ──► rejoining ──► attached ◄──► detached
///     │           ▲  │             │
///     │           │  ▼             │
///     │       reconnecting ◄───────┘ (a machine's tab, its connection gone)
///     │             │
///     └─────────────┴──► lost (also from the others)
/// ```
///
/// Where the tab is has two sides, its connection and its view, and `reconnecting`
/// is the one that keeps them apart: its connection is gone, and its view stays.
///
/// The state follows what the tab's session reports, and not what the person asked
/// for: a view goes, and a fresh one takes over, at a place the session marks.
nonisolated enum TabRelayPhase: Equatable, Sendable {
    /// The tab came back from the last launch with a session that may still run. It
    /// has no view yet: it connects, and its first view is painted by the session.
    /// A session that is gone is replaced by a new one, which the reducer decides.
    case rejoining

    /// A tab of a catalog that is not connected to its session yet: it is, once it is
    /// shown. Its session runs in the agent's holder meanwhile.
    case unattached

    /// The tab has a terminal view, which shows what its session's shell prints.
    case attached

    /// The tab has no terminal view now. Its shell runs on, and what it prints is
    /// kept by the headless terminal until a view is attached again.
    case detached

    /// A tab of a machine in the list whose connection to its holder went on the way,
    /// with nothing said of the session, or whose Mac is not reached any more: the
    /// holder is taken to run on, and nothing is ended. It keeps its last screen when
    /// it had one (`hasView`), dimmed, and takes no typing, until it attaches again,
    /// painted anew, once its machine is reached; a tab that keeps failing to attach while
    /// its machine is reached is `lost` after a limited number of tries.
    case reconnecting(hasView: Bool)

    /// The tab's session is gone, or cannot be spoken to, for this reason. The tab
    /// says so in a terminal view, and stays open.
    case lost(SessionLoss)

    /// Whether the tab has a terminal view, or is about to be given one to say in
    /// why its session is gone.
    var hasView: Bool {
        switch self {
        case .attached, .lost: true
        case .reconnecting(let hasView): hasView
        case .unattached, .rejoining, .detached: false
        }
    }

    /// Why the tab's session is gone, or `nil` while it is not.
    var loss: SessionLoss? {
        guard case .lost(let loss) = self else {
            return nil
        }

        return loss
    }

    /// Whether the tab waits for its machine to be reached again.
    var isReconnecting: Bool {
        if case .reconnecting = self {
            return true
        }

        return false
    }

    /// Whether the tab's session can be asked for a fresh view, or to give its view
    /// up: it is there, and the tab is connected to it.
    var isConnected: Bool {
        switch self {
        case .attached, .detached: true
        case .unattached, .rejoining, .reconnecting, .lost: false
        }
    }
}
