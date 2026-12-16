//
//  SessionLog+System.swift
//  Zutto
//

// The log of a program of Zutto's that runs without a window, the daemon and a
// session's: the system's (`Platform.systemLog`), on macOS under the app's subsystem,
// on Linux under the program's name. A line carries reasons and numbers, never what
// was typed or printed, nor the environment.

public nonisolated extension SessionLog {
    /// The log of a session's program.
    static let ofTheSession = SessionLog.system(category: "Session")

    /// The log of the daemon, and of the app's connections to it.
    static let ofTheDaemon = SessionLog.system(category: "Daemon")

    /// A log that writes to the system's, under a category.
    static func system(category: String) -> SessionLog {
        Platform.systemLog(category: category)
    }
}
