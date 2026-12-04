//
//  SessionLog.swift
//  Hangar
//

/// Where the session side says what happens to it, in words, for whoever runs it to put
/// in a log: `hangar-session` writes them to the system's log, the app does for its end
/// of a connection, and a test keeps them.
///
/// It is handed in, so that nothing on the session side knows of the system's log: the
/// protocol has to build where there is none. A line says how much it matters, so that
/// what went wrong can be told from what merely happened.
///
/// A line carries reasons and numbers, and never what was typed or printed, nor the
/// environment.
nonisolated struct SessionLog: Sendable {
    /// How much a line matters.
    enum Level: Sendable {
        /// Something happened that is worth knowing afterwards: who the window is, how
        /// a connection ended.
        case notice

        /// Something went wrong: what cannot be read, a connection that was given up.
        case error
    }

    private let write: @Sendable (Level, String) -> Void

    /// - Parameter write: Takes each line with its level. It is called on any thread.
    init(_ write: @escaping @Sendable (Level, String) -> Void) {
        self.write = write
    }

    /// A log that keeps nothing.
    static let none = SessionLog { _, _ in }

    func notice(_ line: String) {
        write(.notice, line)
    }

    func error(_ line: String) {
        write(.error, line)
    }
}
