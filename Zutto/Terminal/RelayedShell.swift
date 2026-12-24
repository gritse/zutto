//
//  RelayedShell.swift
//  Zutto
//

import Foundation

/// The shell of a tab behind the relay: a session's shell (`SessionShell`) with the
/// Mac's terminal view, which speaks to the person in this app's words.
typealias RelayedShell = SessionShell<RelayedTerminalView>

/// A session's shell is the shell of a tab, as the tab's session asks it.
extension SessionShell: TabShell {}

extension RelayedShell {
    /// - Parameters:
    ///   - terminal: The tab's view, for a tab that opens now. A tab that finds its
    ///     session again after a launch has none yet: its first view is attached,
    ///     and painted by the session.
    ///   - session: The session side: for a tab a client that speaks the session
    ///     protocol to it, and in a test a fake.
    convenience init(terminal: RelayedTerminalView?, session: any ShellRelaying) {
        // Where the session runs is asked when the words are said, and not now.
        let wording = SessionWording { [session] loss in
            loss.message(onThisMac: session.isOnThisMac)
        } shellNotStarted: { reason in
            String(localized: "The shell could not be started: \(reason)")
        }

        self.init(terminal: terminal, session: session, wording: wording)
    }
}
