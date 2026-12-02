//
//  RelayOutput.swift
//  Hangar
//

/// What the relay hands the window, in order.
nonisolated enum RelayOutput: Equatable, Sendable {
    /// What the window shows of something the shell printed: all of it, with `ST` in
    /// place of each question the headless terminal answered.
    ///
    /// - Parameter read: How many bytes the shell printed for it. The window gives
    ///   that number back once it has shown them, which is what holds back a shell
    ///   that prints faster than the window shows.
    case shellPrinted([UInt8], read: Int)

    /// What the app itself has to show in the terminal.
    case appPrinted([UInt8])

    /// What a program reported about itself is dropped, in the headless terminal by
    /// now and in the window's terminal next, so that the two never differ on it.
    case programStatusCleared

    /// No shell could be started, for this reason. What the person is told about it is
    /// for the side with the window to say, in their language.
    case shellFailedToStart(String)

    /// The shell ended, and the window has shown everything it printed.
    case shellExited(code: Int32?)
}
