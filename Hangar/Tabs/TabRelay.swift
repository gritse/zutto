//
//  TabRelay.swift
//  Hangar
//

/// What a tab on the relay has that another tab has not: its shell is held apart from
/// its terminal view, in a session that outlives the app. So the view can be taken away
/// and made anew while the shell runs, and the tab finds its session again at the next
/// launch.
///
/// A tab is on the relay or not from the moment it opens, and stays so: the setting is
/// read once, for each new tab. A tab that comes back from the last launch with its
/// session is on the relay whatever the setting says by then.
nonisolated struct TabRelay: Equatable, Sendable {
    /// The session the tab runs in, once its terminal has said which one was started
    /// for it, also when that one then could not be started. It is kept between
    /// launches, which is how the tab finds its session again, and it names the
    /// session in the effects that find it and end it. Nil until then.
    var session: SessionID?

    /// Where the tab is with its session and its terminal view: it is about to find
    /// its session again, has a view, has none, or its session is gone.
    var phase = TabRelayPhase.attached

    /// What the program in the tab had finished at or failed with when the person
    /// had seen it, before the app was last quit. A tab that finds its session again
    /// holds it until its session has painted it: the program is marked as news only
    /// if it has come to something else since. Nil otherwise.
    var outcomeSeenBefore: ProgramActivity?

    /// How many views the tab's terminal has had. A fresh one counts on, which is what
    /// tells the window to read the tab's terminal again.
    var viewCount = 1

    /// How often a tab of a catalog tried in a row to attach to a holder that did not
    /// listen yet: the agent tells a session before its holder listens. Back to 0
    /// once it is attached.
    var attachTries = 0

    /// Whether the tab's next attach is the person's Take Back, which takes the
    /// session from another Hangar's window: every other one keeps it.
    var takesBack = false

    /// How many times in a row a catalog's tab tries to attach to a holder that does
    /// not listen yet, a moment apart (`CatalogHandler.Times.reattach`), or has its
    /// ended session started again: a holder that is started listens within a few
    /// seconds.
    static let attachTriesAtMost = 20

    /// The session that closing the tab has to end by its process: one that is
    /// there and that the tab cannot tell to end, because the two do not speak. Any
    /// other session is told through the protocol, is another Hangar's by now, or is
    /// gone, and `nil` says so.
    var sessionOnlyItsProcessCanEnd: SessionID? {
        guard case .lost(let loss) = phase, loss.leavesASessionNobodyCanSpeakTo else {
            return nil
        }

        return session
    }

    /// The session on another machine that closing the tab has that machine asked to
    /// end: one the tab cannot tell itself. That is a session the tab is still
    /// finding, whose connection may not be there yet, and one that may run and
    /// cannot be spoken to. Any other session is told through the protocol, is
    /// another Hangar's by now, or is gone, and `nil` says so.
    var sessionOnlyItsMachineCanEnd: SessionID? {
        phase == .rejoining ? session : sessionOnlyItsProcessCanEnd
    }

    /// The session that ends with the app when the app keeps no layout to find it
    /// by: one the tab has, is finding again, or cannot speak to. A session that
    /// another Hangar shows is that one's, and one that is gone is gone.
    var sessionNobodyWouldFindAgain: SessionID? {
        switch phase {
        case .unattached, .rejoining, .attached, .detached, .reconnecting:
            session

        case .lost:
            sessionOnlyItsProcessCanEnd
        }
    }
}
