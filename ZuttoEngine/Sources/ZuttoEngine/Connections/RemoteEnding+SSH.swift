//
//  RemoteEnding+SSH.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

nonisolated extension RemoteEnding {
    /// How a program on a machine ended, in the words the shared library reads, which
    /// are those of `ssh` run as a program (`MachineProgram.ending`). Every case is
    /// named, so that the compiler asks for a new one.
    ///
    /// | `ZuttoSSH` says | Answered | Said |
    /// |---|---|---|
    /// | A status | `exited` with it | What the program wrote to its standard error |
    /// | A signal ended it, or its channel closed without a status | `cutShort` | Why, in the engine's words |
    /// | Its connection went, or its input could not be sent | `cutShort` | Why, in the engine's words |
    /// | It was closed here, or its connection was, and no status came | `unknown` | Nothing |
    /// | It had not ended in time | `unknown` | Nothing |
    ///
    /// A status is always the machine's: none is made here, so no 255, which reads as
    /// a machine not reached, unless the program itself ended with it. The reasons
    /// have no text of the machine's in them, as the library logs them in the open: a
    /// signal's name is the machine's.
    ///
    /// - Parameter said: What the program wrote to its standard error.
    static func of(_ end: SSHProgramEnd, said: String) -> (how: RemoteEnding, said: String) {
        switch end {
        case .exited(let status):
            (.exited(status), said)

        case .signalled:
            (.cutShort, "a signal ended the program on the machine")

        case .noStatus:
            (.cutShort, "the program ended without a status")

        case .cutOff(.linkEnded):
            (.cutShort, "the connection to the machine ended")

        case .cutOff(.writeFailed):
            (.cutShort, "what was sent to the program could not be handed to the connection")

        case .cutOff(.writeStuck):
            (.cutShort, "what was sent to the program did not leave in time")

        case .closedHere, .notYet:
            (.unknown, "")
        }
    }
}
