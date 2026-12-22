//
//  WindowSizeSide.swift
//  Zutto
//

/// One side of the size the window opens at, which counts only with the other one.
nonisolated enum WindowSizeSide: CaseIterable, Sendable {
    case columns
    case rows

    var key: String {
        switch self {
        case .columns: "window-width"
        case .rows: "window-height"
        }
    }

    /// What can be typed. Zutto counts less than the least as the least.
    var range: ClosedRange<Double> {
        switch self {
        case .columns: Double(WindowGrid.minimumColumns)...1000
        case .rows: Double(WindowGrid.minimumRows)...1000
        }
    }

    /// What it is at first, once the person wants a size: a terminal's of old.
    var usual: Double {
        switch self {
        case .columns: 80
        case .rows: 24
        }
    }
}
