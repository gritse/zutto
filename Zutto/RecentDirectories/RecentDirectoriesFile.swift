//
//  RecentDirectoriesFile.swift
//  Zutto
//

/// The recent directories as their file has them, the last one first. One on this Mac
/// has no machine.
///
/// ```
/// {"directories":[{"path":"/Users/me/work"},{"machine":"Playground","path":"/srv/api"}],"version":1}
/// ```
nonisolated struct RecentDirectoriesFile: Codable, Equatable, Sendable {
    /// The version this build writes, and the newest it reads.
    static let currentVersion = 1

    var version = Self.currentVersion
    var directories: [RecentDirectory]
}
