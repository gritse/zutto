//
//  LayoutPhase.swift
//  Hangar
//

/// Where the window is with the layout saved by the last launch.
nonisolated enum LayoutPhase: Equatable, Sendable {
    /// The saved layout has not been read yet. Nothing is saved in this phase: a save
    /// would replace the last launch's layout with an empty one.
    case idle

    /// Keeping the layout is turned off in the config. Nothing is read and nothing is saved.
    case off

    /// The saved layout is on screen, and every change to it is saved.
    case loaded

    /// Reading or saving failed. The window carries on, and keeps saving its changes;
    /// the next save that works puts the phase back to `loaded`.
    case failed(message: String)

    /// There is a saved layout that this launch must leave alone, because a newer version
    /// wrote it or it cannot be opened right now. Nothing is saved, so it is still there
    /// the next time.
    case suspended(message: String)

    /// The app is quitting and has asked where every shell is, for one last save.
    case closing

    /// The app is quitting. What is saved stays as it is, whatever still happens.
    case closed

    /// Whether the window runs without a layout that the next launch would read: the
    /// settings keep none, what is saved must be left alone, or none was read yet.
    /// What the next launch could only find through the layout is then lost to it.
    /// Once the app is quitting this says no: whether a layout is kept was decided
    /// at the first notice that the app quits, from the phase before it, and a
    /// later notice must not decide it again from the fact that the saving is over.
    var keepsNoLayout: Bool {
        switch self {
        case .idle, .off, .suspended: true
        case .loaded, .failed, .closing, .closed: false
        }
    }

    /// Whether changes to the layout are saved in this phase.
    var isSaving: Bool {
        switch self {
        case .loaded, .failed: true
        case .idle, .off, .suspended, .closing, .closed: false
        }
    }
}
