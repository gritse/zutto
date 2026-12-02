//
//  RelayPaintStep.swift
//  Hangar
//

/// One step of a paint: a size a fresh terminal is given, and the bytes it then reads.
nonisolated struct RelayPaintStep: Equatable, Sendable {
    var cols: Int
    var rows: Int

    /// What the terminal reads once it has that size.
    var bytes: [UInt8]
}
