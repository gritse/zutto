//
//  SSHLink.swift
//  Zutto
//

/// One connection to a machine, logged in, on which programs are run, each in a
/// channel of its own.
///
/// It ends when `close()` is called, when the machine or the network ends it, and when
/// nothing holds it any more. It never ends because a program on it did, and nothing
/// here ends it for want of an answer: whoever doubts it asks `proves`.
public protocol SSHLink: AnyObject, Sendable {
    /// What happens to the connection under the programs: whether the system says its
    /// network carries data, and its end, which is the last event. One reader takes
    /// it. What happened before it was read is kept for it.
    var events: AsyncStream<SSHLinkEvent> { get }

    /// Runs a command there, without a terminal, and answers once the machine said
    /// that it runs.
    ///
    /// The program lives as long as what this hands back: one that nobody holds any
    /// more is closed, as by `close()`.
    ///
    /// - Parameter limit: How long the channel and the machine's answer may take
    ///   together. A program that comes later is ended unseen.
    /// - Throws: `channelRefused` when the machine takes no more programs on this
    ///   connection, which says nothing against the connection; `commandRefused` when
    ///   it took the channel and not the command; `programNotStarted` when the limit
    ///   ran out; `ended` when the connection is gone; `cancelled` when the task that
    ///   asked was, in which case a program that started is closed again.
    func run(_ command: String, within limit: Duration) async throws(SSHTrouble) -> any SSHProgram

    /// Whether the machine still answers: asks it something it has to answer, and
    /// takes any byte that arrives from it afterwards, within the limit, as the
    /// answer. So a connection that is busy carrying a program's output proves itself
    /// by that. It opens no channel, ends nothing and changes nothing on the machine.
    func proves(within limit: Duration) async -> Bool

    /// Ends the connection and every program on it, at once. What programs were sent
    /// and has not left yet is lost: whoever wants it to arrive waits for `drained()`
    /// of each first.
    func close()
}
