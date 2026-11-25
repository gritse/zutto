//
//  LayoutError.swift
//  Hangar
//

/// What can go wrong with the saved layout.
nonisolated enum LayoutError: Error, Equatable {
    /// There is a saved layout, but it cannot be read or is not one this version understands.
    case unreadable(reason: String)

    /// The layout could not be written.
    case unwritable(reason: String)

    /// The failure in words, for the state and the log.
    var message: String {
        switch self {
        case .unreadable(let reason): "The saved layout could not be read: \(reason)"
        case .unwritable(let reason): "The layout could not be saved: \(reason)"
        }
    }
}
