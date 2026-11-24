//
//  FixedConfigLoader.swift
//  Hangar
//

/// Stands in for the file loader in previews and tests: always returns the same settings
/// and reads no file.
struct FixedConfigLoader: ConfigLoading {
    var config = Config()

    func load(isDark: Bool) -> Config {
        config
    }
}
