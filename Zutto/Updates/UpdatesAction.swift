//
//  UpdatesAction.swift
//  Zutto
//

/// Everything that can happen to the window's part of updating the app.
nonisolated enum UpdatesAction: Equatable, Sendable {
    /// The person chose "Check for Updates…".
    case checkRequested

    /// The updater said whether a check can be asked for now.
    case canCheckChanged(Bool)
}
