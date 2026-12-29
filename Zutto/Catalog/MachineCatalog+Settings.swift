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
// The programs that come back with their tabs (`tab-restore-programs`) are told as that
// setting is: to this Mac's agent with the others, to a Linux machine when it connects,
// and to each when the config changes the list, that list alone, an empty one written
// out. A Mac in the list is never told them: it follows its own Zutto.

nonisolated extension MachineCatalog {
    /// The id of the `settings` the window tells its agent: below every id the
    /// window makes, as the heartbeat's, since no answer to it changes anything
    /// (`CatalogOwnID` has all that are taken). An agent before 0.6's step 11b refuses
    /// it, which is no fault.
    static let settingsID = CatalogOwnID.settings

    /// The settings the window tells this Mac's agent, as its config has them, with
    /// the colors in effect once they are known. Of a config that could not be read
    /// (`Config.couldNotBeRead`) the colors alone, here and for a Linux machine: what
    /// is left out stays as the agent has it, where a default would take the person's
    /// list away.
    static func settings(of config: Config, colors: WindowColors?) -> CatalogRequest {
        guard !config.couldNotBeRead else {
            return settings(CatalogSettings(colors: colors))
        }

        return settings(
            CatalogSettings(
                resumeClaude: config.restoresClaudeSessions,
                colors: colors,
                shellIntegration: config.shellIntegration,
                restorePrograms: config.restoredPrograms
            )
        )
    }

    /// What a Linux machine is told as it connects: the colors in effect once they
    /// are known, whether its shells are started with the script that names their
    /// tabs, and the programs that come back with their tabs, as this Mac's config
    /// says. A Mac in the list is told neither of the two: its own Zutto says.
    static func settings(ofLinuxMachineWith config: Config, colors: WindowColors?) -> CatalogRequest {
        guard !config.couldNotBeRead else {
            return settings(CatalogSettings(colors: colors))
        }

        return settings(CatalogSettings(colors: colors, shellIntegration: config.shellIntegration, restorePrograms: config.restoredPrograms))
    }

    /// The colors in effect alone, as a machine in the list is told them: its settings are
    /// its own Zutto's.
    static func settings(colors: WindowColors) -> CatalogRequest {
        settings(CatalogSettings(colors: colors))
    }

    /// Settings as they are told, and no others: what leaves a setting out leaves it
    /// as the agent has it, so that one that changed is told alone.
    static func settings(_ settings: CatalogSettings) -> CatalogRequest {
        .settings(id: settingsID, settings)
    }
}
