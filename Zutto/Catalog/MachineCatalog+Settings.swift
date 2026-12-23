//
//  MachineCatalog+Settings.swift
//  Zutto
//

import ZuttoRelay

// The settings the window tells this Mac's agent, for what the agent does with nobody
// asking (`CatalogSettings`): at every connection and when the config changes them.
// With them go the colors in effect, which the agent hands to the sessions no window
// shows; a machine in the list is told those alone, at every connection and when they
// change, as its sessions shown here follow this Mac's colors. A Linux machine has no
// Zutto of its own to say how its shells are started, so it is told that too, when it
// connects and when the config changes that setting, never with a change of the colors.

nonisolated extension MachineCatalog {
    /// The id of the `settings` the window tells its agent: below every id the
    /// window makes, as the heartbeat's, since no answer to it changes anything. An
    /// agent before 0.6's step 11b refuses it, which is no fault.
    static let settingsID = -2

    /// The settings the window tells this Mac's agent, as its config has them, with
    /// the colors in effect once they are known.
    static func settings(of config: Config, colors: WindowColors?) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(resumeClaude: config.restoresClaudeSessions, colors: colors, shellIntegration: config.shellIntegration))
    }

    /// What a Linux machine is told as it connects, and, without colors, when the
    /// config changes the setting: the colors in effect once they are known, and
    /// whether its shells are started with the script that names their tabs, as this
    /// Mac's config says. A Mac in the list is not told the latter: its own Zutto says.
    static func settings(ofLinuxMachineWith config: Config, colors: WindowColors?) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(colors: colors, shellIntegration: config.shellIntegration))
    }

    /// The colors in effect alone, as a machine in the list is told them: its settings are
    /// its own Zutto's.
    static func settings(colors: WindowColors) -> CatalogRequest {
        .settings(id: settingsID, CatalogSettings(colors: colors))
    }
}
