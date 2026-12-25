//
//  PhoneConnection+Leaving.swift
//  ZuttoEngine
//

internal import ZuttoSSH

// When the app is left, the link is handed over to be closed. A try that is under way
// is not given up at once: the machine may answer within the time the leaving has, and
// a login it refuses then is known and kept, where one that was cut would be offered
// again at the next return. If the app comes back meanwhile, the try is the return's
// try: nothing is asked beside it, whoever asks waits for it, and a link it makes is
// kept. If the time runs out first, the try is cut. Nothing is known of the machine
// by that, so nothing is kept for it here: the state counts the cuts, and holds the
// machine back when they come too often.

extension PhoneConnection {
    /// What a connection hands over when the app is left.
    struct Left {
        /// The link to close, the programs that ride it, whose last words are waited
        /// for first, and what ends when the link did.
        var link: (link: any SSHLink, riders: LinkRiders, ended: AsyncStream<Void>)?

        /// The try that is under way, which is waited for too.
        var attempt: Task<Attempt, Never>?
    }

    /// The app was left. From now on whoever asks is told so at once and nothing is
    /// made, and the link is this connection's no more. A trouble that is kept stays.
    func away() -> Left {
        isThere = false
        awaitThePause()

        // A link that was being proven is left in doubt: nothing proves it now.
        if holding?.proving != nil {
            holding?.riders.doubt()
        }

        return Left(link: takeOut(isHeardOn: true).map { ($0.link, $0.riders, $0.ended) }, attempt: trying?.task)
    }

    /// The time the app's leaving has is over, and this try, which was under way when
    /// it began, has not answered: it is given up, and said as cut. A trouble that was
    /// kept through it stays kept.
    ///
    /// For a try that answered meanwhile, or is the try of an app that came back,
    /// only the wait for the end of a link it closed is given up.
    func cut(_ attempt: Task<Attempt, Never>) {
        attempt.cancel()

        guard let trying, trying.task == attempt, !isThere else {
            return
        }

        self.trying = nil
        report(.cut)
    }
}
