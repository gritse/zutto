//
//  TerminalGrid.swift
//  ZuttoEngine
//

/// The columns and rows of a terminal.
public nonisolated struct TerminalGrid: Hashable, Sendable {
    public let columns: Int
    public let rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }
}
