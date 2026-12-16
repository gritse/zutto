//
//  ProcessEndWatching.swift
//  Zutto
//

/// A watch for a process's end, which says it once to whoever started it
/// (`Platform.watchEnd`): on macOS a dispatch source for the process, on Linux, which
/// has none, a look at the process now and then (`ProcessEndLook`).
public nonisolated protocol ProcessEndWatching: AnyObject, Sendable {
    /// Something suggests that the process ended, as a connection to it that ended:
    /// a watch that looks, looks soon.
    func hint()

    /// Watches no more, and says nothing.
    func cancel()
}
