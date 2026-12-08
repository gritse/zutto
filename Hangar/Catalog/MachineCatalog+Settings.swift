//
//  MachineCatalog+Settings.swift
//  Hangar
//

import HangarRelay

// The settings the window tells this Mac's agent, for what the agent does with nobody
// asking (`CatalogSettings`): at every connection and when the config changes them.

nonisolated extension MachineCatalog {
    /// The id of the `settings` the window tells its agent: below every id the
    /// window makes, as the heartbeat's, since no answer to it changes anything. An
    /// agent before 0.6's step 11b refuses it, which is no fault.
    static let settingsID = -2

    /// The settings the window tells this Mac's agent, as its config has them.
    static func settings(of config: Config) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(resumeClaude: config.restoresClaudeSessions))
    }
}
