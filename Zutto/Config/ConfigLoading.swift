//
//  ConfigLoading.swift
//  Zutto
//

import Foundation

/// Reads the terminal settings from wherever they are stored.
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
}
