//
//  TabRelay.swift
//  Zutto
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

    /// Where the tab is with its session, with the rules of it: its phase, how often
    /// it tried to attach, and whether its next attach takes its session back. The
    /// rules change it, and a tab outside a catalog and the person's taking a view
    /// off set its phase (`phase`).
    var attachment: SessionAttachment

    /// What the program in the tab had finished at or failed with when the person
    /// had seen it, before the app was last quit. A tab that finds its session again
    /// holds it until its session has painted it: the program is marked as news only
    /// if it has come to something else since. Nil otherwise.
    var outcomeSeenBefore: ProgramActivity?

    /// How many views the tab's terminal has had. A fresh one counts on, which is what
    /// tells the window to read the tab's terminal again.
    var viewCount = 1

    /// Where the tab is with its session and its terminal view: it is about to find
    /// its session again, has a view, has none, or its session is gone.
    var phase: TabRelayPhase {
        get {
            attachment.phase
        }
        set {
            attachment = SessionAttachment(phase: newValue, tries: attachment.tries, takesBack: attachment.takesBack)
        }
    }

    /// How often a tab of a catalog tried in a row to attach to a holder that did not
    /// listen yet: the agent tells a session before its holder listens. Back to 0
    /// once it is attached.
    var attachTries: Int {
        attachment.tries
    }

    /// Whether the tab's next attach is the person's Take Back, which takes the
    /// session from another Zutto's window: every other one keeps it.
    var takesBack: Bool {
        get {
            attachment.takesBack
        }
        set {
            attachment = SessionAttachment(phase: attachment.phase, tries: attachment.tries, takesBack: newValue)
        }
    }

    /// How many times in a row a catalog's tab tries to attach to a holder that does
    /// not listen yet, a moment apart (`TabReattaching.usualWait`), or has its
    /// ended session started again: a holder that is started listens within a few
    /// seconds.
    static let attachTriesAtMost = 20

    /// How long a tab tries, as the attachment is handed it: the same number of
    /// times whatever kept it from attaching.
    static let tries = SessionAttachmentTries(notListening: attachTriesAtMost, withoutAnswer: attachTriesAtMost)

    init(
        session: SessionID? = nil,
        phase: TabRelayPhase = .attached,
        outcomeSeenBefore: ProgramActivity? = nil,
        viewCount: Int = 1,
        attachTries: Int = 0,
        takesBack: Bool = false
    ) {
        self.session = session
        self.attachment = SessionAttachment(phase: phase, tries: attachTries, takesBack: takesBack)
        self.outcomeSeenBefore = outcomeSeenBefore
        self.viewCount = viewCount
    }

    /// The session that closing the tab has to end by its process: one that is
    /// there and that the tab cannot tell to end, because the two do not speak. Any
    /// other session is told through the protocol, is another Zutto's by now, or is
    /// gone, and `nil` says so.
    var sessionOnlyItsProcessCanEnd: SessionID? {
        guard case .lost(let loss) = phase, loss.leavesASessionNobodyCanSpeakTo else {
            return nil
        }

        return session
    }

    /// The session that ends with the app when the app keeps no layout to find it
    /// by: one the tab has, is finding again, or cannot speak to. A session that
    /// another Zutto shows is that one's, and one that is gone is gone.
    var sessionNobodyWouldFindAgain: SessionID? {
        switch phase {
        case .unattached, .rejoining, .attached, .detached, .reconnecting:
            session

        case .lost:
            sessionOnlyItsProcessCanEnd
        }
    }
}
