//
//  ClosingAction.swift
//  Hangar
//

/// Everything that can happen to the closing of the window and what is in it, and to
/// quitting.
///
/// A request to close a tab or a workspace is not here: it comes from the tab strip or
/// the sidebar, as a `TabAction` or a `WorkspaceAction`, and the workspaces reducer
/// brings it to `askBeforeClosing`. One question is open at a time. While it is, a
/// request to close anything, or to quit, is ignored.
nonisolated enum ClosingAction: Equatable, Sendable {
    // MARK: Requests

    /// The person asked to close the window, or the window is about to close. Closing
    /// it quits the app, which asks about running processes as it does for any request
    /// to quit. Once the app is quitting, there is nothing left to ask.
    ///
    /// The window does not wait for what comes of it: whether it may close is in the
    /// state before the request, as `windowMayClose`.
    case windowCloseRequested

    /// The app was asked to quit, by the person or by the system. With something still
    /// running, the person is asked first, unless the Mac is shutting down, restarting or
    /// logging the person out: then the app quits without a question.
    ///
    /// The app is waiting for an answer, and every request gets one, as the effect
    /// `answerQuit`: at once, or when the person has answered the question.
    case quitRequested(isSystemShutdown: Bool)

    // MARK: Answers

    /// The answer to "what is still running in this?": the names of the processes, or
    /// none when every shell in the target is idle. With none, the target closes; with
    /// some, the person is asked. Only the effect that asked sends it.
    case runningProcessesChecked(target: CloseTarget, processNames: [String])

    /// The person confirmed closing what was asked about.
    case confirmed

    /// The person confirmed ending every session of this Mac, and also the sessions
    /// older Hangars left running.
    case confirmedWithLeftovers

    /// The person decided to keep what was asked about.
    case cancelled
}
