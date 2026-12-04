//
//  SessionLoss.swift
//  Hangar
//

/// Why a tab's session is gone, when the window did not let go of it.
///
/// A tab on the relay has no shell without its session, and no session inside the app
/// to fall back to. So the tab says what happened, in its terminal, and stays open for
/// the person to read it and close it, and the tab's state says so too
/// (`TabRelayPhase.lost`). How each is worded is in `SessionLoss+Text.swift`.
///
/// What ended the connection decides which it is (`SessionClientListener`):
///
/// | What ended the connection | The loss |
/// |---|---|
/// | No session listens, or the connection ended before the session's `hello` | `unreachable` |
/// | It ended after `hello` without `CLOSE`; `CLOSE` `terminated` | `sessionEnded` |
/// | `CLOSE` `protocol`; bytes that cannot be read; no `hello` in time | `protocolError` |
/// | `CLOSE` `replaced` | `replaced` |
/// | `CLOSE` `version`; no version in common; `CLOSE` with a reason this build does not know | `otherVersion` |
/// | No session could be started | `couldNotStart` |
nonisolated enum SessionLoss: Equatable, Sendable {
    /// No session could be started for the tab, because of this.
    case couldNotStart(SessionLaunchError)

    /// No session is there to speak to: nothing listens on its socket, or the
    /// connection ended before the session said anything. At launch this is what
    /// "the session is gone" is made of, and the tab then gets a new one.
    case unreachable

    /// The session was there and has ended: its process is gone, or was told to end.
    case sessionEnded

    /// The session is there and cannot be spoken to: one side sent what the other
    /// could not read, or the session accepted the connection and said nothing.
    case protocolError

    /// Another window took the session: a second copy of the app that shows the
    /// same tabs. The session runs on, for that one.
    case replaced

    /// The session speaks no version of the session protocol that this app speaks, or
    /// ended the connection for a reason this app does not know, as a newer session
    /// may: it is there, and this app cannot use it.
    case otherVersion

    /// Whether the session still runs, as far as this side knows, with no way for
    /// this tab to speak to it. Closing such a tab ends the session by its process,
    /// because nothing else can.
    var leavesASessionNobodyCanSpeakTo: Bool {
        switch self {
        case .protocolError, .otherVersion: true
        case .couldNotStart, .unreachable, .sessionEnded, .replaced: false
        }
    }
}
