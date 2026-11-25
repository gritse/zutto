//
//  LayoutError.swift
//  Hangar
//

/// What can go wrong with the saved layout.
nonisolated enum LayoutError: Error, Equatable {
    /// The saved layout is damaged: its content is not a layout. It is moved out of the
    /// way, and the app starts a new one.
    case unreadable(reason: String)

    /// There is a saved layout that this launch must leave alone: a newer version of the
    /// app wrote it, or the file cannot be opened right now. It stays where it is.
    case inaccessible(reason: String)

    /// The layout could not be written.
    case unwritable(reason: String)

    /// The failure in words, for the state and the log.
    var message: String {
        switch self {
        case .unreadable(let reason): "The saved layout could not be read: \(reason)"
        case .inaccessible(let reason): "The saved layout is left as it is: \(reason)"
        case .unwritable(let reason): "The layout could not be saved: \(reason)"
        }
    }
}
