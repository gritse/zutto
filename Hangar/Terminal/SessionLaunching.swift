//
//  SessionLaunching.swift
//  Hangar
//

/// Starts the session of a tab on the relay, and hands back the session side as the
/// window has it. The live one starts a `hangar-session` process for the tab
/// (`SessionProcessLauncher`). A test hands in one that starts nothing.
///
/// Where a session runs is known here and nowhere above: the tab's session is told
/// that its shell runs behind the relay, and is handed what this returns.
protocol SessionLaunching: AnyObject {
    /// Starts a session for the tab. Its shell is started later, through the session
    /// side this returns.
    ///
    /// - Throws: `SessionLaunchError` when no session could be started. There is no
    ///   other place for the tab to run in: it says so, and stays open.
    func launch(for tab: WorkspaceTab.ID) throws(SessionLaunchError) -> any ShellRelaying
}
