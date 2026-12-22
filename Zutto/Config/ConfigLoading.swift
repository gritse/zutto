//
//  ConfigLoading.swift
//  Zutto
//

import Foundation

/// Reads the terminal settings from wherever they are stored, and changes them there.
protocol ConfigLoading {
    /// The settings for the light or the dark appearance. Whatever cannot be read
    /// comes back as defaults.
    func load(isDark: Bool) -> Config

    /// Opens the config file in the person's text editor, after writing the default
    /// config there when there is none.
    func openForEditing() async throws(ConfigFileError)

    /// The config file, with the default config written there first when there is
    /// none, as for editing.
    func fileToEdit() throws(ConfigFileError) -> URL

    /// Changes settings in the config file in place, all of the changes in one write.
    /// What the file says is read anew, and nothing else in it changes.
    func edit(_ edits: [ConfigEdit]) throws(ConfigFileError)

    /// The names of the themes a `theme` setting can give, the person's own first.
    func themeNames() -> [String]
}
