//
//  ToolContext.swift
//  Zutto
//

import Foundation

/// What `zutto` runs with: the environment, which says where the config is
/// (`ZUTTO_HOME`, as for the app), the app it came with, and how it asks a running
/// Zutto to read the config again. A test hands in its own.
nonisolated struct ToolContext: Sendable {
    var environment: [String: String]

    /// The folder of the themes that come with Zutto, or `nil` for a tool outside an app.
    var bundledThemes: URL?

    /// The version of the Zutto the tool came with, or `nil` for a tool outside an app.
    var version: String?

    /// Asks the Zutto that reads the config folder at this path to read it again, and
    /// says whether one answered in time.
    var reload: @Sendable (String) -> Bool

    /// The places the config is in, as the app finds them.
    var locations: StorageLocations {
        StorageLocations(environment: environment)
    }
}

nonisolated extension ToolContext {
    /// The tool as it runs: inside `Zutto.app/Contents/Helpers/`, also when it is
    /// started through the link in Application Support, which is followed to find
    /// the app.
    static func live(executable: String?, environment: [String: String]) -> ToolContext {
        let app = executable.flatMap(ToolBundle.init(executable:))

        return ToolContext(
            environment: environment,
            bundledThemes: app?.bundledThemes,
            version: app?.version,
            reload: { folder in ConfigReloadSignal.ask(folder: folder) }
        )
    }
}
