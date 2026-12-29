//
//  SessionAttachment.swift
//  Zutto
//

/// Where a tab is with its session, and the rules of it: when the tab attaches,
/// attaches again, waits for its machine, leaves its session to another Zutto that
/// shows it, or says that it is lost.
///
/// Each function says what happened, changes the value and hands back what the app is
/// to do about the tab's session, in order (`SessionAttachmentEffect`). What happened
/// in a phase it means nothing to changes nothing and asks for nothing. The value
/// knows no clock, no machine and no catalog: what a rule needs of them is handed in.
/// `sessionRuns`, wherever it is asked, is whether the tab's session runs, as its
/// machine's catalog has it: one that ended is never attached to.
///
/// What an app sees to itself:
///
/// - Which tabs are on screen, how many stay attached and what a tab shows
///   meanwhile. `show` is said for a tab on screen after everything that can leave
///   it waiting: an agent's word, a freeing, a tab tried again or put away. It
///   changes nothing for a tab that does not wait, so an app can say it after
///   whatever happened.
/// - A loss asks for nothing: the tab is `lost`, and the app reads `phase.loss`
///   afterwards and says it, in a view it gives a tab that has none, or in whatever
///   it covers the tab with.
/// - A connection that was let go of reports nothing more. Its end comes later, and
///   told as `lost` it would be taken for the end of the connection the tab has by
///   then: the tab would say that it is lost, or let go of the new one.
/// - An app can make any value, as when a tab comes back from the last launch, and
///   so sets what is its own alone, as a view the person took off a tab
///   (`detached`). Nothing else changes a value but these functions.
///
/// One thing an agent tells can mean several of these for a tab. An app says them
/// in this order, and then `show` for the tabs on screen: `restarted`,
/// `startRefused`, `unshown` for no window, `unshown` for a session that ended,
/// `shownElsewhere`, `started`, `machineWentAway`, `machineIsSuspected`,
/// `machineIsBack`, `machineWasThere`. `shownElsewhere` comes before the last two, or a
/// tab that waits makes one attach that the session refuses.
public nonisolated struct SessionAttachment: Equatable, Sendable {
    /// Where the tab is with its session and its view.
    public private(set) var phase: SessionAttachmentPhase {
        didSet {
            keepsConnection = keepsConnection && phase.isReconnecting
        }
    }

    /// How often in a row the tab tried again after it could not attach: to a holder
    /// that did not listen yet, a session that said nothing, or a machine that was
    /// not reached. Back to 0 once it is attached, and whenever its tries count anew.
    public private(set) var tries: Int

    /// Whether a tab that waits for its machine still has the connection it had, as far
    /// as the tab was told: its machine is suspected to be gone (`machineIsSuspected`),
    /// and it has not ended (`lost`) or been let go of since. Should the machine turn out to
    /// have been there all along, the tab goes on with it (`machineWasThere`). `false`
    /// in every other phase.
    private(set) var keepsConnection = false

    public init(phase: SessionAttachmentPhase, tries: Int = 0) {
        self.phase = phase
        self.tries = tries
    }

    // MARK: What the app and the person do

    /// The tab is on screen. One that waits attaches, when its session runs; any
    /// other is left as it is, so this can be said as often as the tab is shown. It
    /// never takes a session from another Zutto's window: a tab that does is told
    /// `takeBack`.
    ///
    /// - Parameter sessionRuns: Whether the tab's session runs, and the app is not
    ///   having it started: one being started attaches when its holder listens
    ///   (`started`).
    public mutating func show(sessionRuns: Bool) -> [SessionAttachmentEffect] {
        guard phase == .unattached, sessionRuns else {
            return []
        }

        phase = .rejoining

        return [.attach(takingBack: false)]
    }

    /// The app puts the tab away, wherever it is with its session: it is not on
    /// screen, and it keeps no connection to its session meanwhile, or the attach it
    /// waited for is no longer its own. It waits to be shown again, as a tab not
    /// attached yet, its tries counted anew.
    public mutating func putAway() -> [SessionAttachmentEffect] {
        guard phase != .unattached else {
            return []
        }

        phase = .unattached
        tries = 0

        return [.letGo]
    }

    /// The person's Take Back, of a tab another Zutto took: it attaches at once,
    /// taking the session from whatever window shows it. Taking back is for that one
    /// attach: where it cannot start now, the tab waits to be shown, as a tab not
    /// attached yet, and the attach it makes then keeps another Zutto's window, so
    /// that nothing nobody asked for takes a session.
    ///
    /// - Parameter attachesNow: Whether the tab is on screen and its session runs,
    ///   and the app is not having it started: what `show` would attach it by.
    public mutating func takeBack(attachesNow: Bool) -> [SessionAttachmentEffect] {
        guard phase == .lost(.replaced) else {
            return []
        }

        guard attachesNow else {
            phase = .unattached

            return [.letGo]
        }

        phase = .rejoining

        return [.letGo, .attach(takingBack: true)]
    }

    /// The person asked to try the tab again, or the app does for them. One that is
    /// attaching connects again now; one that lost its session waits to be shown, as
    /// a tab not attached yet, its tries counted anew, as it is the person's word.
    /// One another Zutto took is left to its Take Back (`takeBack`), and one that
    /// waits for its machine to its machine (`machineIsBack`).
    public mutating func tryAgain() -> [SessionAttachmentEffect] {
        switch phase {
        case .rejoining:
            return [.attach(takingBack: false)]

        case .lost(let loss) where loss != .replaced:
            phase = .unattached
            tries = 0

            return [.letGo]

        case .unattached, .attached, .detached, .reconnecting, .lost:
            return []
        }
    }

    /// The agent was asked to start the tab's session again, which had ended: the tab
    /// attaches once the agent answers that its holder listens (`started`), its tries
    /// counted anew. Whether the session ended and the agent can be asked is the
    /// app's to know.
    public mutating func startAsked() -> [SessionAttachmentEffect] {
        switch phase {
        case .unattached:
            phase = .rejoining
            tries = 0

            return []

        case .lost:
            phase = .rejoining
            tries = 0

            return [.letGo]

        case .rejoining, .attached, .detached, .reconnecting:
            return []
        }
    }

    // MARK: What the session and its connection say

    /// The session painted the tab a view. A tab that waits for its machine goes on
    /// waiting, with the view, and one that says its session is lost goes on saying
    /// so; any other is attached. Its tries count anew.
    public mutating func attached() {
        tries = 0

        switch phase {
        case .unattached, .rejoining, .attached, .detached:
            phase = .attached

        case .reconnecting:
            phase = .reconnecting(hasView: true)

        case .lost:
            break
        }
    }

    /// The tab's connection to its session ended, for this reason.
    ///
    /// On another machine, a connection that ended without a word from the session is
    /// no loss: an attached tab waits with its last screen, takes no typing and
    /// attaches later; one that had no view waits to be shown; one still attaching
    /// that did not reach its machine waits too, a limited number of times in a row;
    /// and one that waits already goes on waiting, whatever it is told.
    ///
    /// Anywhere, a tab still attaching whose holder does not listen yet, or whose
    /// session does not answer, lets go and attaches later, a limited number of times
    /// in a row. Everything else is the loss of the session, which the tab says.
    ///
    /// - Parameters:
    ///   - onAnotherMachine: Whether the session is reached over a connection to
    ///     another machine, which can go while the session runs on.
    ///   - limits: How often the tab tries again, as the app has it.
    public mutating func lost(_ loss: SessionLoss, onAnotherMachine: Bool, tries limits: SessionAttachmentTries) -> [SessionAttachmentEffect] {
        if onAnotherMachine, let effects = waitForMachine(after: loss, tries: limits) {
            return effects
        }

        let allowed: Int

        switch loss {
        case .unreachable: allowed = limits.notListening
        case .noAnswer: allowed = limits.withoutAnswer
        case .couldNotStart, .couldNotReach, .connectionLost, .sessionEnded, .protocolError, .replaced, .olderVersion, .otherVersion: allowed = 0
        }

        guard phase == .rejoining, tries < allowed else {
            phase = .lost(loss)

            return []
        }

        tries += 1

        return [.letGo, .attachLater]
    }

    /// What a connection that ended on the way to another machine means for the tab,
    /// or `nil` when it is no such end.
    private mutating func waitForMachine(after loss: SessionLoss, tries limits: SessionAttachmentTries) -> [SessionAttachmentEffect]? {
        let wasNotReached: Bool

        switch loss {
        case .couldNotReach: wasNotReached = true
        case .couldNotStart, .connectionLost, .noAnswer, .unreachable, .sessionEnded, .protocolError, .replaced, .olderVersion, .otherVersion: wasNotReached = false
        }

        switch phase {
        case .reconnecting:
            keepsConnection = false

            return []

        case .attached where loss == .connectionLost:
            phase = .reconnecting(hasView: true)

            return [.refuseTyping, .attachLater]

        case .detached where loss == .connectionLost:
            phase = .unattached

            return [.letGo]

        case .rejoining where loss == .connectionLost || wasNotReached:
            guard tries < limits.notListening else {
                return nil
            }

            phase = .reconnecting(hasView: false)
            tries += 1

            return [.attachLater]

        case .unattached, .rejoining, .attached, .detached, .lost:
            return nil
        }
    }

    /// The moment an `attachLater` asked for has come. A tab that waits for its
    /// machine attaches when the machine is reached, and otherwise goes on waiting
    /// for it (`machineIsBack`); one still attaching connects again. Any other does
    /// not try any more, and is left as it is.
    ///
    /// - Parameters:
    ///   - machineIsReached: Whether the tab's machine is reached now. Only a tab
    ///     that waits for its machine is asked.
    ///   - sessionRuns: Whether the tab's session runs: one that ended meanwhile
    ///     waits to be shown. Only a tab that waits for its machine is asked.
    public mutating func attachDue(machineIsReached: Bool, sessionRuns: Bool) -> [SessionAttachmentEffect] {
        switch phase {
        case .reconnecting:
            return machineIsReached ? attachAfterWaiting(sessionRuns: sessionRuns) : []

        case .rejoining:
            return [.attach(takingBack: false)]

        case .unattached, .attached, .detached, .lost:
            return []
        }
    }

    // MARK: What the machine and its agent say

    /// The tab's machine is not reached any more. An attached tab waits with its last
    /// screen and takes no typing: its connection, which rides the same way, may not
    /// have noticed yet. Nothing is ended.
    public mutating func machineWentAway() -> [SessionAttachmentEffect] {
        guard phase == .attached else {
            return []
        }

        phase = .reconnecting(hasView: true)

        return [.refuseTyping]
    }

    /// Nothing comes from the tab's machine, which may not be reached any more, or be
    /// slow for a moment. An attached tab waits as when the machine went away, and keeps
    /// its connection in case the machine was there all along (`machineWasThere`).
    public mutating func machineIsSuspected() -> [SessionAttachmentEffect] {
        let effects = machineWentAway()

        keepsConnection = keepsConnection || !effects.isEmpty

        return effects
    }

    /// The tab's machine was there all along, over the connection everything for it
    /// rides: the suspicion was unfounded. A tab whose own connection never ended is
    /// attached again as it was, takes typing again, and is painted no new view, as its
    /// connection went on printing into the one it has. One whose connection did end
    /// attaches anew, as when the machine is back (`machineIsBack`).
    ///
    /// - Parameter sessionRuns: Whether the tab's session runs.
    public mutating func machineWasThere(sessionRuns: Bool) -> [SessionAttachmentEffect] {
        guard keepsConnection, phase == .reconnecting(hasView: true) else {
            return machineIsBack(sessionRuns: sessionRuns)
        }

        phase = .attached

        return [.takeTyping]
    }

    /// The tab's machine is reached again. A tab that waits for it lets go of what it
    /// had and attaches anew, its tries counted anew; one whose session ended
    /// meanwhile waits to be shown.
    ///
    /// - Parameter sessionRuns: Whether the tab's session runs.
    public mutating func machineIsBack(sessionRuns: Bool) -> [SessionAttachmentEffect] {
        guard phase.isReconnecting else {
            return []
        }

        tries = 0

        return attachAfterWaiting(sessionRuns: sessionRuns)
    }

    /// The agent answered that the holder of the tab's session, started at the app's
    /// request, listens: a tab that waits, or waits for this answer, attaches. One
    /// that was attached meanwhile stays as it is.
    public mutating func started() -> [SessionAttachmentEffect] {
        guard phase == .unattached || phase == .rejoining else {
            return []
        }

        phase = .rejoining

        return [.attach(takingBack: false)]
    }

    /// The agent answered that the holder of the tab's session could not be started:
    /// the tab says that no session is there. Nothing tries by itself after that:
    /// the next attach is the person's (`tryAgain`, `startAsked`).
    public mutating func startRefused() {
        guard phase == .unattached || phase == .rejoining else {
            return
        }

        phase = .lost(.unreachable)
    }

    /// The tab's session, which had ended, runs again: started by the agent or by
    /// another window. A tab that lost its session waits to be shown, its tries
    /// counted anew. One another Zutto took stays as it is.
    public mutating func restarted() -> [SessionAttachmentEffect] {
        guard let loss = phase.loss, loss != .replaced else {
            return []
        }

        phase = .unattached
        tries = 0

        return [.letGo]
    }

    /// Another Zutto's window shows the tab's session now. A tab that waits for its
    /// machine does not attach again by itself, which would take the session back:
    /// it says that another Zutto shows it. Any other is left as it is: its own
    /// connection says so when it is refused.
    public mutating func shownElsewhere() -> [SessionAttachmentEffect] {
        guard phase.isReconnecting else {
            return []
        }

        phase = .lost(.replaced)

        return [.letGo]
    }

    /// No window shows the tab's session any more, or the session ended: a tab that
    /// another Zutto took waits to be shown, as one that is not attached. That is no
    /// taking back, as nobody else shows it.
    public mutating func unshown() -> [SessionAttachmentEffect] {
        guard phase == .lost(.replaced) else {
            return []
        }

        phase = .unattached

        return [.letGo]
    }

    /// A tab that waited for its machine attaches anew, or waits to be shown when its
    /// session does not run.
    private mutating func attachAfterWaiting(sessionRuns: Bool) -> [SessionAttachmentEffect] {
        guard sessionRuns else {
            phase = .unattached

            return [.letGo]
        }

        phase = .rejoining

        return [.letGo, .attach(takingBack: false)]
    }
}
