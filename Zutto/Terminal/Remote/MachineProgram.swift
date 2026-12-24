//
//  MachineProgram.swift
//  Zutto
//

import ZuttoProtocol

/// A program run on a machine over its connection (`MachineConnection.run`), which
/// carries a protocol on its standard input and output: the agent's `connect`, or its
/// `attach` to a session.
public nonisolated protocol MachineProgram: Sendable {
    /// The program's standard input and output. Closing it ends the program's input.
    var transport: any WireTransport { get }

    /// How the program ended and what was said on standard error, asked once the
    /// transport ended. Its end follows the transport's within a moment. Should
    /// nothing say so within this long, nothing is known of it (`unknown`).
    ///
    /// It is asked at most once, and for many a program never: nobody asks about a
    /// tab that was closed. A program must not need the question to let go of what
    /// it holds.
    ///
    /// It is also asked after this side closed the transport, as when an agent said
    /// no `hello` in time or its connection was ended here. The answer is then the
    /// program's own status when that comes in time, and `unknown` when it does not,
    /// never `cutShort`: a transport that this side closed is no connection that
    /// went, and read as one a silent agent would be a machine not reached, and
    /// every connection ended here would put the machine's in doubt.
    ///
    /// The answer is in the words of `ssh` run as a program, which is what reads it
    /// (`RemoteStatus`, `RemoteAgentChannel.trouble`): a status may be the program's
    /// own, the machine's shell's or `ssh`'s, 255 is `ssh` itself failing, and what
    /// was said is `ssh`'s and the program's in one text. A way to a machine that is
    /// no `ssh` program answers so:
    ///
    /// - The program ended with a status: `exited`, with what it wrote to its
    ///   standard error as what was said.
    /// - The connection to the machine went, or the program's end came without a
    ///   status: `cutShort`, with why as what was said.
    /// - Never `exited(255)` of its own making: that reads as a machine not reached.
    /// - A machine that refuses one more program is no end at all: `run` throws
    ///   `sessionsRefused`.
    func ending(within limit: Duration) async -> (how: RemoteEnding, said: String)
}
