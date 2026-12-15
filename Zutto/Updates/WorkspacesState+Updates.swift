//
//  WorkspacesState+Updates.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// Tells the updater the config's settings when they are not the ones it was told
    /// last, the first read of the config too, which starts it. A read that changed
    /// neither tells it nothing.
    mutating func followUpdateSettings() -> [WorkspacesEffect] {
        let settings = config.updateSettings

        guard settings != updates.told else {
            return []
        }

        updates.told = settings

        return [.updates(.apply(settings))]
    }
}
