//
//  AppBuild.swift
//  ZuttoEngine
//

/// What a build of the app is. The app on a phone and Zutto on the person's machines are never built together, so a
/// screen says what the app is, and whoever compares it with a machine's Zutto reads it there.
public nonisolated struct AppBuild: Hashable, Sendable {
    /// The release the app was built from.
    public let version: String

    /// The app's own build number.
    public let number: String

    /// The commit the app was built from, as the build wrote it; `nil` when it wrote none.
    public let commit: String?

    /// Whether it reaches the Zuttos of Debug builds on the machines, and never the person's own: so that trying a
    /// build never touches the person's sessions. A build whose bundle identifier has `debug` among its parts does.
    public let reachesDebugAgents: Bool

    public init(version: String, number: String, commit: String? = nil, reachesDebugAgents: Bool) {
        self.version = version
        self.number = number
        self.commit = commit
        self.reachesDebugAgents = reachesDebugAgents
    }
}
