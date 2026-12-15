//
//  UpdatesReducer.swift
//  Zutto
//

/// Applies an action to the window's part of updating the app, and returns what the
/// updater is asked for. The settings it is told are followed after a read of the
/// config (`WorkspacesState.followUpdateSettings`), not here.
nonisolated func updatesReduce(updates: inout UpdatesState, action: UpdatesAction) -> [UpdatesEffect] {
    switch action {
    case .checkRequested:
        guard updates.canCheck else {
            return []
        }

        return [.check]

    case .canCheckChanged(let canCheck):
        updates.canCheck = canCheck

        return []
    }
}
