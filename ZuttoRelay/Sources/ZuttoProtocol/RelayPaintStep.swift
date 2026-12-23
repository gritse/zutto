//
//  RelayPaintStep.swift
//  Zutto
//

/// One step of a paint: a size a fresh terminal is given, and the bytes it then reads.
public nonisolated struct RelayPaintStep: Equatable, Sendable {
    public var cols: Int
    public var rows: Int

    /// What the terminal reads once it has that size.
    public var bytes: [UInt8]

    package init(cols: Int, rows: Int, bytes: [UInt8]) {
        self.cols = cols
        self.rows = rows
        self.bytes = bytes
    }
}
