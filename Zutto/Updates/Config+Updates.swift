//
//  Config+Updates.swift
//  Zutto
//

nonisolated extension Config {
    /// What the updater goes by: `auto-update`, `check` or `off`, and
    /// `auto-update-channel`, `stable` or `beta`. A value the table does not take keeps
    /// the default.
    var updateSettings: UpdateSettings {
        var settings = UpdateSettings()

        if let check = string("auto-update") {
            settings.checksAutomatically = check.lowercased() != "off"
        }

        if let channel = string("auto-update-channel").flatMap({ UpdateChannel(rawValue: $0.lowercased()) }) {
            settings.channel = channel
        }

        return settings
    }
}
