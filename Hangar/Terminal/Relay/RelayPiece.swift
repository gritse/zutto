//
//  RelayPiece.swift
//  Hangar
//

/// A part of what a shell printed, as the relay hands it on.
nonisolated enum RelayPiece: Equatable, Sendable {
    /// Bytes that ask nothing: text, and escape sequences that only tell a terminal
    /// what to do.
    case output([UInt8])

    /// One whole escape sequence that may be a question to the terminal, such as
    /// `CSI c`. Whether it is one shows when a terminal is given it: it answers or not.
    case question([UInt8])
}
