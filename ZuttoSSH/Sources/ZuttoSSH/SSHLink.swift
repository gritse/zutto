//
//  SSHLink.swift
//  Zutto
//

/// One connection to a machine, logged in, on which programs are run, each in a
/// channel of its own.
///
/// It ends when `close()`, `abort()` or `abortNow()` is called, when the machine or
/// the network ends it, and when nothing holds it any more, which is a `close()`. It never ends because
/// a program on it did, and nothing here ends it for want of an answer: whoever doubts
/// it asks `proves`, and gives up one that does not answer with `abort()`.
///
/// `close()` ends it in order, and what was sent still arrives; `abort()` gives it
/// up, and nothing more of it is sent.
public protocol SSHLink: AnyObject, Sendable {
    /// What happens to the connection under the programs: whether the system says its
    /// network carries data, and its end, which is the last event. One reader takes
    /// it. What happened before it was read is kept for it.
    var events: AsyncStream<SSHLinkEvent> { get }

    /// When any byte arrived from the machine last, whatever it was for. An answer waits
    /// behind what programs printed before it, for a long time on a slow line: while this
    /// moves on, one that is late says nothing against the connection.
    var heard: ContinuousClock.Instant { get }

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

    /// Whether the machine has read everything that was sent on the connection until now:
    /// asks it something behind that, and takes only its reply. What a program prints
    /// meanwhile is no reply, as `proves` takes it for one. So whoever sends a lot can wait
    /// until the last of it is through, before what others send waits behind the next. It
    /// opens no channel, ends nothing and changes nothing on the machine.
    ///
    /// The reply itself waits behind what programs printed before it, which can be long on a
    /// slow line, so nothing but silence says that none will come.
    ///
    /// - Parameters:
    ///   - silence: How long nothing at all arrives before it is given up.
    ///   - limit: How long the reply is waited for in all, whatever arrives.
    func answers(silence: Duration, within limit: Duration) async -> Bool

    /// Ends the connection and every program on it, at once and in order. What
    /// programs were sent and has not left yet is lost: whoever wants it to arrive
    /// waits for `drained()` of each first. What has left, the system still delivers,
    /// and goes on trying to for minutes while no network carries it: so this is for
    /// a connection that answers, and for nothing whose arrival is in doubt.
    func close()

    /// Gives the connection up: ends it and every program on it at once, and has the
    /// system send nothing more of it, neither what it has not sent yet nor again
    /// what the machine has not said it got. So what was sent and did not reach the
    /// machine by now never does.
    ///
    /// What the machine's own system took before, while its SSH server stood still,
    /// this side cannot take back. The machine is asked one last thing behind it,
    /// which has OpenSSH end, when it runs on, before it hands a program what was
    /// sent; any other server, and whatever the server has read already, is not held
    /// by that.
    ///
    /// After a `close()` it changes nothing: what the system still held of a
    /// connection that was closed in order, it sends.
    ///
    /// It returns at once, and the connection's end follows as its last event once
    /// the system has reset it, a moment later: whoever must not be halted before
    /// that waits for the event, or has no time and calls `abortNow()`.
    func abort()

    /// Gives the connection up with no time left, as when the system is about to
    /// halt the app: the machine is asked nothing, and this returns only once the
    /// system has reset the connection, which takes it a millisecond or two, or
    /// after a fifth of a second all the same. It holds the calling thread that
    /// long, and is not for the connection's own.
    func abortNow()
}
