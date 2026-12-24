//
//  SSHProgramEnd.swift
//  Zutto
//

/// How a program on a machine ended, as far as this side knows.
public enum SSHProgramEnd: Equatable, Sendable {
    /// It ended with this status: its own, or the machine's shell's.
    case exited(Int32)

    /// A signal ended it there: its name without `SIG`, as the machine said it, cut
    /// to 200 characters and without control characters.
    case signalled(String)

    /// The machine closed its channel and said neither a status nor a signal.
    case noStatus

    /// It was cut off from this side, and nothing is known of the program itself.
    case cutOff(SSHCutOff)

    /// It, or its connection, was closed here, and no status came afterwards.
    case closedHere

    /// It had not ended when the limit ran out.
    case notYet
}
