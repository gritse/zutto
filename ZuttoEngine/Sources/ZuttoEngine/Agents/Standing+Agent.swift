//
//  Standing+Agent.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

nonisolated extension Standing {
    /// Where the app stands with a machine: the one function that says it, of where
    /// the engine is with the machine's connection and of what the shared library's
    /// part of the state says of its agent.
    ///
    /// | The agent | The connection | It stands |
    /// |---|---|---|
    /// | Followed (`.ready`) | A link | `.connected` |
    /// | Followed | None any more | What the connection says, below |
    /// | Being connected to, or not asked yet | A link | `.connecting(.agent)` |
    /// | Being connected to, or not asked yet | None, and nothing wrong | `.connecting(.reaching)` |
    /// | Being connected to, or not asked yet | Failed, without a key, or held back | That trouble |
    /// | Hands over to a newer one, and is tried again | | `.updating` |
    /// | Not reached, as its way to the machine failed or waits for the person | | The connection's trouble, as it said it |
    /// | Not reached otherwise, and tried again | Failed since, or did not prove itself | The connection's trouble: what happened since, which the next try meets |
    /// | Not reached otherwise, and tried again | Anything else | The agent's trouble, at the stage of the agent |
    /// | Not reached otherwise, and tried no more | Whatever happened to it since | The agent's trouble: it lasts, and nothing asks the machine again by itself |
    ///
    /// A trouble says whether it is tried again by itself: one the agent's follower
    /// tries again is, and so is a machine that is asked when its hold ends
    /// (`ConnectionRecord.isOwedATryByTheHold`).
    ///
    /// - Parameters:
    ///   - connection: The machine's connection, or `nil` while it has none.
    ///   - catalog: What the shared library's part says of the machine's agent, or
    ///     `nil` while the agent is not followed.
    init(connection: ConnectionRecord?, catalog: MachineCatalog?) {
        switch catalog?.phase {
        case .ready where connection?.phase.hasLink == true:
            self = .connected

        // Its link went, and whoever follows the agent has not heard of it yet: it
        // will, and tries again.
        case .ready:
            self = Standing(connecting: connection, isTriedAgain: connection?.waitsFor == nil)

        case nil, .connecting:
            self = Standing(connecting: connection, isTriedAgain: connection?.isOwedATryByTheHold == true)

        case .reconnecting(.handingOver):
            self = .updating

        case .reconnecting(let trouble):
            self = .troubled(Trouble(of: trouble, connection: connection, isTriedAgain: true))

        case .unreachable(let trouble):
            self = .troubled(Trouble(of: trouble, connection: connection, isTriedAgain: false))
        }
    }

    /// Where the app stands with a machine whose agent is not followed now and has
    /// said nothing against it: what its connection says.
    private init(connecting connection: ConnectionRecord?, isTriedAgain: Bool) {
        if let trouble = connection.flatMap({ Trouble(ofConnection: $0, isTriedAgain: isTriedAgain) }) {
            self = .troubled(trouble)
        } else {
            self = .connecting(connection?.phase.hasLink == true ? .agent : .reaching)
        }
    }
}

nonisolated extension Trouble {
    /// What a machine's connection says is wrong, or `nil` while nothing is: a try
    /// that is under way, a link, and a link let go of for want of a rider are no
    /// trouble. Only another machine's host key stays said through a try that the
    /// engine began itself (`ConnectionRecord.otherHostKey`).
    init?(ofConnection connection: ConnectionRecord, isTriedAgain: Bool) {
        switch connection.phase {
        case .trying:
            guard let trouble = connection.otherHostKey else {
                return nil
            }

            self.init(of: trouble, isTriedAgain: isTriedAgain)

        case .idle, .open, .doubted, .resting:
            return nil

        // The machine was reached before, and does not answer now.
        case .unproven:
            self.init(.noAnswer, isTriedAgain: isTriedAgain)

        // Nothing was asked of the machine, so it failed before the machine was reached.
        case .withoutKey:
            self.init(.phoneKeyUnusable, at: .reaching, isTriedAgain: isTriedAgain)

        // Nothing is known of the machine, and nothing asks it for a while: to the
        // person it is one that did not answer, which they can have tried again.
        case .heldBack:
            self.init(.noAnswer, isTriedAgain: isTriedAgain)

        case .failed(let trouble):
            self.init(of: trouble, isTriedAgain: isTriedAgain)
        }
    }

    /// What a screen is told of an agent that was not reached, by what the shared
    /// library says of it: every case is named, so that the compiler asks for a new
    /// one.
    ///
    /// The shared library says of a way to the machine that failed only that the
    /// machine was not reached, or that the way waits for the person, in words. What
    /// it was is asked of the connection, which has it as it was said: a trouble of
    /// the connection's own, also through the try after it, or a program the machine
    /// did not run on a link that works. Where the connection says nothing, the word
    /// names the kind.
    ///
    /// Whatever the agent said, it said over a link that worked. A connection that
    /// says something is wrong now says what happened since, and that is what stands
    /// while the machine is tried again, as the next try meets it. A trouble of the
    /// agent's that lasts, as no Zutto there, stands whatever happened to the link
    /// since: nothing asks the machine again, and what the person can do is about
    /// the agent.
    ///
    /// What the machine said is cut to a line, cleaned and shortened as what `ssh`
    /// says is (`RemoteStatus.reason(in:)`): what an agent refuses with, too, which
    /// is another machine's text.
    init(of trouble: CatalogTrouble, connection: ConnectionRecord?, isTriedAgain: Bool) {
        if isTriedAgain, let now = connection.flatMap({ Trouble(ofConnection: $0, isTriedAgain: isTriedAgain) }) {
            self = now

            return
        }

        switch trouble {
        case .notReached(let word), .needsThePerson(let word):
            if let known = Trouble(lastOf: connection, isTriedAgain: isTriedAgain) {
                self = known
            } else if let notRun = connection?.notRun, connection?.phase.hasLink == true {
                self.init(ofProgramNotRun: notRun, isTriedAgain: isTriedAgain)
            } else if let kind = Kind(rawValue: word) {
                self.init(kind, isTriedAgain: isTriedAgain)
            } else {
                self.init(.connectionLost, at: connection?.phase.hasLink == true ? .agent : nil, isTriedAgain: isTriedAgain)
            }

        // A Mac without Zutto, or one where it was never opened; a Linux machine
        // without `zutto-session`, or with one it cannot run.
        case .notInstalled, .programNotFound:
            self.init(.agentMissing, isTriedAgain: isTriedAgain)

        case .agentNotRunning, .notListening:
            self.init(.agentNotRunning, isTriedAgain: isTriedAgain)

        // It took the connection and said nothing, or stopped answering: unless the
        // connection says what happened to the link meanwhile.
        case .noAnswer, .noReply:
            if let known = Trouble(lastOf: connection, isTriedAgain: isTriedAgain) {
                self = known
            } else {
                self.init(.agentSilent, isTriedAgain: isTriedAgain)
            }

        case .olderVersion, .tooOld:
            self.init(.agentTooOld, isTriedAgain: isTriedAgain)

        case .otherVersion:
            self.init(.thisAppTooOld, isTriedAgain: isTriedAgain)

        // The connection to the agent ended without a word. Where the link went with
        // it, the connection says why; otherwise the link is there, and the agent
        // ended it.
        case .connectionEnded:
            if let known = Trouble(lastOf: connection, isTriedAgain: isTriedAgain) {
                self = known
            } else {
                self.init(.connectionLost, at: .agent, isTriedAgain: isTriedAgain)
            }

        // It kept handing over, and is followed no more by itself.
        case .handingOver, .unreadable:
            self.init(.agentFailed, isTriedAgain: isTriedAgain)

        case .refused(_, let said):
            self.init(.agentFailed, said: RemoteStatus.reason(in: said), isTriedAgain: isTriedAgain)

        case .linkFailed(_, let said), .agentNotStarted(let said):
            self.init(.agentFailed, said: said, isTriedAgain: isTriedAgain)
        }
    }

    /// What a machine's connection says is wrong now, or said last, through the try
    /// that follows (`ConnectionRecord.failedWith`); `nil` when nothing was.
    private init?(lastOf connection: ConnectionRecord?, isTriedAgain: Bool) {
        guard let connection else {
            return nil
        }

        if let now = Trouble(ofConnection: connection, isTriedAgain: isTriedAgain) {
            self = now
        } else if let last = connection.failedWith.flatMap({ Trouble(of: $0, isTriedAgain: isTriedAgain) }) {
            self = last
        } else {
            return nil
        }
    }

    /// What a screen is told of a program the machine did not run on a link that
    /// works, which is how its agent is reached.
    private init(ofProgramNotRun trouble: SSHTrouble, isTriedAgain: Bool) {
        switch trouble {
        case .channelRefused:
            self.init(.tooManySessions, isTriedAgain: isTriedAgain)

        case .programNotStarted:
            self.init(.agentSilent, isTriedAgain: isTriedAgain)

        default:
            self.init(.agentFailed, isTriedAgain: isTriedAgain)
        }
    }
}
