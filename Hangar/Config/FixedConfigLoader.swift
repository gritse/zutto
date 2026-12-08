//
//  FixedConfigLoader.swift
//  Hangar
//

/// Stands in for the file loader in previews and tests: always returns the same settings,
/// reads no file and opens none, and counts how often it was asked to open the config.
final class FixedConfigLoader: ConfigLoading {
    var config: Config

    /// Set to make opening the config fail.
    var openError: ConfigFileError?

    /// How often the config was asked to be opened for editing.
    private(set) var openedForEditing = 0

    init(config: Config = Config()) {
        self.config = config
    }

    func load(isDark: Bool) -> Config {
        config
    }

    func openForEditing() async throws(ConfigFileError) {
        openedForEditing += 1

        if let openError {
            throw openError
        }
    }
}
