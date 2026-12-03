//
//  RelaySession+ShellRelaying.swift
//  Hangar
//

// The session side can be called by the window as it is, without the session protocol
// in between. No tab does: each speaks the protocol to its session through
// `SessionClient`, and it is the session's server that calls `RelaySession`. This is
// kept for tests, which hand a relayed shell the session side itself.
//
// The protocol is the window's view of that side, so it is declared on this side, and
// the session side itself knows nothing of it.

extension RelaySession: ShellRelaying {
    /// The session side itself is never lost to whoever calls it.
    var loss: SessionLoss? {
        nil
    }
}
