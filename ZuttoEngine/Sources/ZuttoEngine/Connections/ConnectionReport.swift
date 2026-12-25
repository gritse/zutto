//
//  ConnectionReport.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Something a machine's connection did. One connection gives many of them: each try,
/// whoever began it, each doubt and its proof, each end of a link.
nonisolated enum ConnectionReport: Equatable, Sendable {
    /// A try began: the engine's own, or one that whoever asked for the connection
    /// began.
    case trying

    /// The try made a link.
    case opened

    /// The try failed, and why, as `ZuttoSSH` says it.
    case failed(SSHTrouble)

    /// The app was left while the try was under way, and the time its leaving has
    /// ran out before the machine answered: the try was given up. Nothing is known
    /// of the machine by it; this phone's key may have been offered in it.
    case cut

    /// The try made a link after the app was left: the machine took the login, and
    /// the link was closed again and never handed out.
    case unused

    /// There was no key to log in with, so nothing was asked of the machine.
    case noKey

    /// The moment until which the connection was held back is over, with the app in
    /// front.
    case pauseOver

    /// The link is in doubt, and is being proven.
    case doubted

    /// The link answered.
    case proven

    /// The link did not answer in time, and was ended.
    case unproven

    /// Nothing rode the link for half a minute, and it was let go.
    case rested

    /// The network or the machine ended the link.
    case ended(SSHLinkEnd)

    /// A program was asked of the link that is there, and the machine did not run
    /// it: it takes no more programs on the link (`channelRefused`), refused the
    /// command, or did not answer in time. The link is as it was.
    case notRun(SSHTrouble)

    /// A program runs on the link after one that was not run.
    case ran
}
