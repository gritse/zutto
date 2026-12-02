//
//  RelayOutput.swift
//  Hangar
//

/// What the relay hands the window, in order.
nonisolated enum RelayOutput: Equatable, Sendable {
    /// What the window shows of something the shell printed: all of it but the
    /// questions the headless terminal answered. Nothing, when it was only those.
    case shellPrinted([UInt8])

    /// What the app itself has to show in the terminal.
    case appPrinted([UInt8])

    /// What a program reported about itself is dropped, in the headless terminal by
    /// now and in the window's terminal next, so that the two never differ on it.
    case programStatusCleared

    /// The shell ended, and the window has shown everything it printed.
    case shellExited(code: Int32?)
}
