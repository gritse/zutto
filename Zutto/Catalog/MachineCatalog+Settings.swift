//
//  MachineCatalog+Settings.swift
//  Zutto
//

import ZuttoRelay

// The settings the window tells this Mac's agent, for what the agent does with nobody
// asking (`CatalogSettings`): at every connection and when the config changes them.
// With them go the colors in effect, which the agent hands to the sessions no window
// shows; a machine in the list is told those alone, at every connection and when they
// change, as its sessions shown here follow this Mac's colors.

nonisolated extension MachineCatalog {
    /// The id of the `settings` the window tells its agent: below every id the
    /// window makes, as the heartbeat's, since no answer to it changes anything. An
    /// agent before 0.6's step 11b refuses it, which is no fault.
    static let settingsID = -2

    /// The settings the window tells this Mac's agent, as its config has them, with
    /// the colors in effect once they are known.
    static func settings(of config: Config, colors: WindowColors?) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(resumeClaude: config.restoresClaudeSessions, colors: colors))
    }

    /// The colors in effect alone, as a machine in the list is told them: its settings are
    /// its own Zutto's.
    static func settings(colors: WindowColors) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(colors: colors))
    }
}
