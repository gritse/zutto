//
//  RelayPiece.swift
//  Zutto
//

/// A part of what a shell printed, as the relay hands it on.
nonisolated enum RelayPiece: Equatable, Sendable {
    /// Bytes that ask nothing: text, and escape sequences that only tell a terminal
    /// what to do.
    case output([UInt8])

    /// One whole escape sequence that may be a question to the terminal, such as
    /// `CSI c`. Whether it is one shows when a terminal is given it: it answers or not.
    case question([UInt8])

    /// A terminal that read the pieces before this one is sure to be between sequences
    /// again, where it was not before. It comes only where the splitter was asked to
    /// mark it (`RelaySplitter.marksTheEndOfASequence`).
    case betweenSequences

    /// The next piece starts with an application command, `ESC _`, which may be a
    /// graphics command: what is to come before it goes here. It comes only while the
    /// splitter is asked to mark these places (`RelaySplitter.marksApplicationCommands`).
    case applicationCommand
}
