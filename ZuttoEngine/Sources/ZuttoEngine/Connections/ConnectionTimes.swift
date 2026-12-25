//
//  ConnectionTimes.swift
//  ZuttoEngine
//

/// How long each thing a machine's connection does may take. Reaching the machine and
/// logging in have their limits in `SSHLimits`.
nonisolated struct ConnectionTimes: Equatable, Sendable {
    /// How long running a program may take, the machine's answer included. A machine
    /// that says nothing by then puts the link in doubt.
    var run = Duration.seconds(5)

    /// How long a doubted link has to prove itself, with any byte from the machine.
    var proof = Duration.seconds(3)

    /// How long a link is kept while no program rides it.
    var idle = Duration.seconds(30)

    /// How long what was sent has to arrive once the app was left: a link that could
    /// not be closed behind the machine's word by then is given up.
    var leaving = Duration.seconds(2)

    /// How long a machine's agent has to answer `hello`, once its program runs: more
    /// than that program may hold the line for while the agent there hands over to a
    /// newer one, or is started.
    var agentHello = Duration.seconds(60)

    /// How long a machine is held back after it did not take a login, or after the
    /// app's leaving cut its tries too often (`ConnectionRecord.heldBackUntil`). Only
    /// the person asks sooner.
    static let refusedLoginPause = Duration.seconds(60)

    /// How many tries of one connection the app's leaving may cut within that time
    /// before the machine is held back: the third is.
    static let cutsAtMost = 3
}
