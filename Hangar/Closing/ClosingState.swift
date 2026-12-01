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

    /// What the app answers to a request to quit, read right after the request was sent:
    /// it quits, it is asking the person first, or it carries on because another
    /// question is open.
    var quitReply: QuitReply {
        if isQuitting {
            return .now
        }

        return confirmation?.target == .app ? .later : .cancel
    }

    /// Whether the window may close, read right after a request to close it was sent:
    /// it may once the app is quitting. Until then the request is a request to quit,
    /// which asks first when something is still running, and the window stays.
    var windowMayClose: Bool {
        isQuitting
    }
}
