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

    /// Reading or saving failed. The window carries on, and keeps saving its changes.
    case failed(message: String)

    /// The app is quitting and has asked where every shell is, for one last save.
    case closing

    /// The app is quitting. What is saved stays as it is, whatever still happens.
    case closed

    /// Whether changes to the layout are saved in this phase.
    var isSaving: Bool {
        switch self {
        case .loaded, .failed: true
        case .idle, .off, .closing, .closed: false
        }
    }
}
