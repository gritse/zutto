//
//  TabShellKind.swift
//  Hangar
//

/// Which way a tab's shell runs, which is decided when the tab opens and stays so.
///
/// The state decides it, and the effect that starts the tab's session carries it, so
/// the session is made as the state says and reads no setting for it.
nonisolated enum TabShellKind: Equatable, Sendable {
    /// The tab's terminal view runs the shell itself.
    case direct

    /// A session holds the shell behind the relay, and the window speaks the session
    /// protocol to it. Where that session runs is for whatever starts it to know.
    case relayed
}
