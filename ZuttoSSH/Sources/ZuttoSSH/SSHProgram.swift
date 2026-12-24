//
//  SSHProgram.swift
//  Zutto
//

/// A program that runs on a machine, in a channel of a connection: its standard input
/// and output as bytes, what it wrote to its standard error, and how it ended.
public protocol SSHProgram: Sendable {
    /// The program's standard output, whole and in order, in chunks that are cut
    /// anywhere. It ends when the program's output ended, when its connection went,
    /// and when `close()` was called here. One reader takes it. While that one does
    /// not read, about a megabyte waits here and as much again as the channel's
    /// window takes, 8 MiB, in the SSH library; then the machine is held back.
    var received: AsyncStream<[UInt8]> { get }

    /// Hands bytes to the program's standard input, whole and in the order of the
    /// calls. It never waits. Nothing is lost in silence: bytes that could not be
    /// handed over, or did not leave within `SSHLimits.write`, end the program, which
    /// then says so (`SSHProgramEnd.cutOff`). Only what is sent after
    /// `close()` or after the program's end is dropped.
    func send(_ bytes: [UInt8])

    /// Ends the program's input behind what was sent, which still arrives, and reads
    /// no more of its output. A program that does not go when its input ended is cut
    /// off after `SSHLimits.closing`; one whose status the machine has said is let go
    /// of at once, also while something there keeps its channel open.
    func close()

    /// Returns once nothing that was sent waits to leave this side any more, or the
    /// program is over. It has no limit of its own: bytes that do not leave end the
    /// program after `SSHLimits.write`, which is when this returns at the latest.
    func drained() async

    /// How the program ended, waited for up to the limit. Once it answers anything
    /// but `notYet`, all of the program's output was handed to `received`: output
    /// that comes after its status is waited for.
    ///
    /// After `close()` here, or of its connection, the answer is the program's own
    /// status or signal when the machine said one, also while its channel is still
    /// open, and `closedHere` when it did not in time: never `cutOff`.
    func ended(within limit: Duration) async -> SSHProgramEnd

    /// What the program wrote to its standard error so far, the first 16 KB of it, as
    /// the program wrote it: text of the machine's choosing.
    var said: String { get }
}
