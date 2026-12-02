//
//  RelayInput.swift
//  Hangar
//

/// What happens to a tab's shell and its window that the relay has to know of, in the
/// order it happened.
nonisolated enum RelayInput: Equatable, Sendable {
    /// The shell, or a program in it, printed these bytes.
    case shellPrinted([UInt8])

    /// The app itself has these bytes to show in the terminal: the sequences that clear
    /// it, or the message that the shell ended.
    case appPrinted([UInt8])

    /// The window's terminal has this many columns and rows now.
    case windowResized(cols: Int, rows: Int)

    /// What the window knows has changed: its colors, or the size of a cell.
    case windowChanged(WindowFacts)

    /// The program that reported its status is gone without withdrawing it.
    case programStatusCleared

    /// The shell ended, with this exit code, or `nil` when a signal ended it.
    case shellExited(code: Int32?)
}
