//
//  LaunchedSession.swift
//  Hangar
//

/// What starting a session for a tab hands back, at once: which session it is, for
/// the tab to keep, and the session side as the window has it. The session itself is
/// still being started then. What goes wrong with that, the session side tells.
struct LaunchedSession {
    /// Which session it is: what the tab keeps between launches to find it again.
    let id: SessionID

    /// The session side, which can be told things from now on.
    let session: any ShellRelaying
}
