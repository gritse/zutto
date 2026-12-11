//
//  RelaySplitter+Bytes.swift
//  Zutto
//

// The bytes the splitter tells sequences and strings by.

nonisolated extension RelaySplitter {
    static let bell: UInt8 = 0x07
    static let cancel: UInt8 = 0x18
    static let substitute: UInt8 = 0x1A

    /// `ST` as one byte.
    static let stringTerminator: UInt8 = 0x9C

    /// The controls that are one byte from 0x80 on, `ST` among them.
    static let eightBitControls: ClosedRange<UInt8> = 0x80...0x9F

    /// The parameter and intermediate bytes of a control sequence.
    static let controlSequenceBody: ClosedRange<UInt8> = 0x20...0x3F

    /// The bytes a control sequence ends in.
    static let controlSequenceFinals: ClosedRange<UInt8> = 0x40...0x7E

    /// The final bytes of the control sequences that may be questions.
    static let askingFinals = Set("cnpqtu".utf8)

    /// The bytes that may stand between `ESC` and the final byte of a sequence that is
    /// neither a control sequence nor a string, as `(` does in `ESC ( B`.
    static let intermediates: ClosedRange<UInt8> = 0x20...0x2F

    /// The bytes such a sequence ends in.
    static let escapeFinals: ClosedRange<UInt8> = 0x30...0x7E

    /// What follows `ESC` to open a string that is handed on at once: `APC`, `PM` and
    /// `SOS`.
    static let unfollowedStrings = Set("_^X".utf8)
}
