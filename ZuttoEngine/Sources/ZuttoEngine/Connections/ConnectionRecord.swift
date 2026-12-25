//
//  ConnectionRecord.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// The one connection to a machine, and where the engine is with it.
nonisolated struct ConnectionRecord: Equatable, Sendable {
    /// Names the connection, not one try of it: a machine keeps its number through
    /// every try, every link that is made and ends, each leaving and each return, and
    /// gets another only when it is reached elsewhere or as somebody else: at
    /// another host or port, as another user, or with another key of this phone's. A
    /// report that names another number is of a connection that is no more, and is
    /// dropped.
    let number: Int

    var phase = ConnectionPhase.idle

    /// The trouble the connection keeps because only the person can mend it, of
    /// which whoever asks is told at once while no network is touched. It is what the
    /// phase says, but for a try that a return to the app began meanwhile: the
    /// trouble is kept through such a try, and is what the machine waits for again
    /// when the try comes to nothing.
    var waitsFor: SSHTrouble?

    /// Why the program that was asked of the link last was not run, when the machine
    /// did not run it: as `ZuttoSSH` says it, `channelRefused` for a machine that
    /// takes no more programs on one connection. `nil` again once a link opens or a
    /// program runs. The link is there all the while, so the phase does not tell it.
    var notRun: SSHTrouble?

    /// When the machine was last asked for a login that it did not take: it refused
    /// this phone's key; or it had refused it, was asked again by a return, and that
    /// try was not finished in time or was cut by the app's leaving. Not when the
    /// machine is asked, as a try may never get that far: one without a network asked
    /// for no login. `nil` again once the machine takes a login.
    var loginNotTakenAt: ContinuousClock.Instant?

    /// The moments at which the app's leaving cut a try of this connection before the
    /// machine answered, those that lay within `ConnectionTimes.refusedLoginPause`
    /// of the last one. One such try is no trouble: the machine is as one that was
    /// not asked yet, and the return asks it again at once. This phone's key may have
    /// been offered in each, though, and a machine bans whoever asks too often: the
    /// third (`ConnectionTimes.cutsAtMost`) holds the machine back. A link that opens
    /// and the person's own try begin the count anew, and so does another
    /// connection, as a changed record and another key of this phone's bring.
    var cuts: [ContinuousClock.Instant] = []
}

nonisolated extension ConnectionRecord {
    /// Until when the machine is held back: nothing asks it for a login before, but
    /// the person. That is `ConnectionTimes.refusedLoginPause` after it last did not
    /// take a login, and after the app's leaving cut a try of it for the third time,
    /// whichever ends later. The reducer heeds it in what the engine asks by itself,
    /// and tells it to the connection (`ConnectionsEffect.holdBack`), which holds to
    /// it whoever asks through `MachineConnection`. A moment that is past holds
    /// nothing back.
    var heldBackUntil: ContinuousClock.Instant? {
        let taken = loginNotTakenAt.map { $0 + ConnectionTimes.refusedLoginPause }

        guard cuts.count >= ConnectionTimes.cutsAtMost, let last = cuts.last else {
            return taken
        }

        let cut = last + ConnectionTimes.refusedLoginPause

        return taken.map { max($0, cut) } ?? cut
    }

    /// Whether the machine is held back at this moment. Without a moment, as where a
    /// machine is asked because the person changed something, nothing is held back.
    func isHeldBack(at now: ContinuousClock.Instant?) -> Bool {
        guard let now, let heldBackUntil else {
            return false
        }

        return now < heldBackUntil
    }
}
