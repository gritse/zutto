//
//  SessionLifetime.swift
//  Hangar
//

/// When a session is done, as a value: what it knows of its window and its shell, and
/// what follows from each thing its server tells (`SessionServerEvent`). The session
/// process asks this, and does not look at its shell or its connections itself.
///
/// A session lives while it has a shell that runs, or a window:
///
/// | What happens | What follows |
/// |---|---|
/// | A window replaces the one before at its `hello` | It goes on with a window: no window went |
/// | A connection ends, and the shell runs | It goes on without a window |
/// | A connection ends, and no shell runs | It ends |
/// | The shell ends with no window connected | It ends |
/// | The shell ends with a window connected | It goes on until that window goes |
/// | No window came in time, and no shell runs | It ends |
nonisolated struct SessionLifetime: Equatable, Sendable {
    /// Where a session's shell is.
    enum Shell: Equatable, Sendable {
        /// No window had one started yet.
        case notStarted

        case running

        /// It ended, or could not be started.
        case ended
    }

    /// Why a session is done.
    enum End: Equatable, Sendable {
        /// Its window went, and no shell runs: none was started, or it has ended.
        case windowGoneWithoutAShell

        /// Its shell ended while no window was connected.
        case shellEndedWithoutAWindow

        /// Nobody connected after it was started, and no shell runs.
        case nobodyCame
    }

    /// What follows from something that happened.
    enum Step: Equatable, Sendable {
        /// Nothing: the session goes on as it is.
        case goOn

        /// The session has no window from here on, and its shell runs on.
        case goOnWithoutAWindow

        /// The session is done.
        case end(End)
    }

    private(set) var shell = Shell.notStarted

    /// Whether a window is connected and has said who it is.
    private(set) var hasWindow = false

    /// Takes what the server tells.
    mutating func take(_ event: SessionServerEvent) -> Step {
        switch event {
        case .windowConnected:
            hasWindow = true

            return .goOn

        case .windowGone:
            hasWindow = false

            return shell == .running ? .goOnWithoutAWindow : .end(.windowGoneWithoutAShell)

        case .shellStarted:
            shell = .running

            return .goOn

        // The window that is there is still to read what the shell left, and what
        // the app says of its end.
        case .shellEnded:
            shell = .ended

            return hasWindow ? .goOn : .end(.shellEndedWithoutAWindow)
        }
    }

    /// The time a first window has to come ran out. A session nobody connected to,
    /// as when the app went between starting it and connecting, ends by itself.
    func firstWindowTimeRanOut() -> Step {
        guard !hasWindow, shell != .running else {
            return .goOn
        }

        return .end(.nobodyCame)
    }
}
