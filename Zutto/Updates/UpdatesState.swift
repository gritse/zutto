//
//  UpdatesState.swift
//  Zutto
//

/// What the window knows of the updater.
nonisolated struct UpdatesState: Equatable, Sendable {
    /// The settings the updater was last told. `nil` until the config was first read,
    /// which is also before the updater started.
    var told: UpdateSettings?

    /// Whether a check can be asked for now, as the updater says: "Check for Updates…"
    /// is greyed out while it cannot, as before the updater started.
    var canCheck = false
}
