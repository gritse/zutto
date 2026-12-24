//
//  CatalogTrouble.swift
//  Zutto
//

/// Why a machine's agent could not be reached, the last time it was tried: what the
/// window's note says (`CatalogNote`), and what a machine's standing will say of it.
public nonisolated enum CatalogTrouble: Error, Equatable, Sendable {
    /// Nobody listens on the agent's socket, as the system said it.
    case notListening(String)

    /// The agent took the connection and did not answer `hello` in time.
    case noAnswer

    /// What the agent answered cannot be read.
    case unreadable

    /// The agent refused the connection, with this status and message: as a `hello`
    /// with no version in common.
    case refused(status: Int32, message: String)

    /// The agent ended the connection, and none answered on the tries after it.
    case connectionEnded

    /// A request went unanswered for too long: the connection was given up.
    case noReply

    /// The machine was not reached: `ssh` failed, saying this, or the shared
    /// connection could not be made.
    case notReached(String)

    /// The way to the machine waits for the person, for this, and nothing else mends
    /// it (`SessionLaunchError.needsThePerson`): the machine is not reached, and is
    /// never tried again by itself, only when the person asks. What it waits for is
    /// said as its maker said it, without a host, a user or a key.
    case needsThePerson(String)

    // What a Mac's agent, reached through `ssh` and its link, can be kept from by.

    /// The Mac has no link to an agent of this build kind (127): Zutto was never
    /// opened there, or is not installed.
    case notInstalled

    /// Nobody listens on the Mac's agent socket (69): its agent is not running.
    case agentNotRunning

    /// The agent speaks no version of the catalog's protocol this app speaks, and is
    /// newer than this app: its least version is above this app's newest.
    case otherVersion

    /// The agent speaks no version of the catalog's protocol this app speaks, and is
    /// older than this app: its newest version is below this app's least, as an
    /// agent from before 0.1.6 is to one that keeps folders. On a Linux machine it
    /// is said as `tooOld`.
    case olderVersion

    /// The agent was handing the catalog over to a newer one, and no keeper answered
    /// in time (75, or 76 again on the connection made after it).
    case handingOver

    /// The link ended with another status, saying this.
    case linkFailed(status: Int32, said: String)

    // What a Linux machine's agent, `zutto-session` reached through `ssh`, can be
    // kept from by.

    /// `zutto-session` was not found there, neither on the `PATH` of a command run
    /// through `ssh` nor in `~/.local/bin`, or cannot be run (127, 126, or 2 for a
    /// program of another processor's: `RemoteStatus.cannotRunTheProgram`).
    case programNotFound

    /// `zutto-session` there does not know the agent's words (64): it is of a Zutto
    /// before the catalog.
    case tooOld

    /// `zutto-session` there could not start its agent (69), saying this.
    case agentNotStarted(said: String)
}

nonisolated extension CatalogTrouble {
    /// Whether it says that the machine itself, or the connection to it, is not there:
    /// `ssh` could not reach it, or could not make the shared connection again after it
    /// was put in doubt, or the way to it waits for the person. The tabs' connections,
    /// which ride the same, are taken for lost too. An agent that stopped answering
    /// may be the agent's own trouble (the next try, through a connection checked
    /// anew, says which), and one that is not running, not installed, of another
    /// version or handing over is on a machine that was reached, whose holders still
    /// answer.
    var saysTheMachineIsNotReached: Bool {
        switch self {
        case .notReached, .needsThePerson: true
        case .noReply, .noAnswer, .connectionEnded, .notListening: false
        case .agentNotRunning, .notInstalled, .otherVersion, .olderVersion, .handingOver, .refused, .unreadable, .linkFailed: false
        case .programNotFound, .tooOld, .agentNotStarted: false
        }
    }

    /// Whether it says that the machine was reached, whatever kept its agent: `ssh`
    /// ran the agent's program there, and its holders answer. An agent that stopped
    /// answering, did not answer `hello`, ended the connection without a word or
    /// whose socket nobody listens on leaves that open: the next try says.
    var saysTheMachineIsReached: Bool {
        switch self {
        case .agentNotRunning, .notInstalled, .otherVersion, .olderVersion, .handingOver, .refused, .unreadable, .linkFailed: true
        case .programNotFound, .tooOld, .agentNotStarted: true
        case .notReached, .needsThePerson, .noReply, .noAnswer, .connectionEnded, .notListening: false
        }
    }
}

nonisolated extension CatalogTrouble {
    /// Whether it says that the machine's agent is older than this Zutto, which an
    /// update there mends.
    public var asksForAnUpdateThere: Bool {
        switch self {
        case .olderVersion, .tooOld: true
        default: false
        }
    }
}
