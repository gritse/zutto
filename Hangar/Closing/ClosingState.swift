//
//  ClosingState.swift
//  Hangar
//

/// Where the window is with closing: the question that is open, and whether the app is
/// on its way out.
nonisolated struct ClosingState: Equatable, Sendable {
    /// Set while the window asks whether to close something that is still running a process.
    var confirmation: CloseConfirmation?

    /// Whether the app is on its way out: nothing was running when it was asked to quit,
    /// the person said yes, or the Mac is shutting down.
    var isQuitting = false

    /// Whether the window may close: it may once the app is quitting. Until then a
    /// request to close it is a request to quit, which asks first when something is
    /// still running, and the window stays.
    var windowMayClose: Bool {
        isQuitting
    }
}
