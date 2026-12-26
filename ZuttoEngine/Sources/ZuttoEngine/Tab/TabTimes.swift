//
//  TabTimes.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// How long the open tab waits, and how often it tries: the phone's own.
nonisolated struct TabTimes: Equatable, Sendable {
    /// How long a tab waits before it attaches again.
    var reattach = Duration.milliseconds(250)

    /// After how long an attach without a picture is slow.
    var slow = Duration.seconds(15)

    /// How long a session has to say `hello` once the program that reaches it runs.
    var hello = Duration.seconds(15)

    /// How long the machine has to say how the program of a closed attach ended,
    /// and as long once more behind a proof its link passed
    /// (`TabClientMaking.endedInOrder`).
    var ending = Duration.seconds(2)

    /// How long after something was typed the session has to print for the print to
    /// say that it arrived. What comes sooner may have been on its way already, as a
    /// spinner's next frame, and says nothing.
    var answer = Duration.seconds(3)

    /// For how long after something was typed a print that came sooner than
    /// `answer` counts for nothing: as long as a link that stopped carrying can take
    /// to be found out. That is the quiet the follower of the machine's agent lets
    /// pass before it asks and its wait for the answer (5 s and 10 s,
    /// `CatalogHandler.Times.remoteMachine`), the proof that follows, as the
    /// machines' connections were given its time (3 s, `ConnectionTimes.proof`),
    /// and `answer` once more, as a print that was on its way can come that late:
    /// 21 s, which follow when one of them changes.
    func foundOut(proof: Duration) -> Duration {
        (CatalogHandler.Times.remoteMachine.silenceUntilGivenUp ?? .zero) + proof + answer
    }

    /// How often a tab tries again. A holder that does not listen yet is asked
    /// again at once, for five seconds in all. A session that is there and says
    /// nothing takes all of `hello` each time, so the second try without an answer is
    /// the last: half a minute, where the Mac's twenty would be five.
    static let tries = SessionAttachmentTries(notListening: 20, withoutAnswer: 1)
}
