//
//  RecentDirectoriesStoring.swift
//  Zutto
//

/// Keeps the recent directories between launches, and knows this Mac's home folder,
/// which is not one of them. The app has one in a file (`FileRecentDirectoriesStore`),
/// tests and previews one in memory (`InMemoryRecentDirectoriesStore`).
protocol RecentDirectoriesStoring {
    /// This Mac's home folder as the system tells a shell's directory: with its links
    /// followed.
    var home: String { get }

    /// The directories, the last one first, or none when nothing was saved yet.
    func load() throws(RecentDirectoriesError) -> [RecentDirectory]

    /// Replaces what was saved.
    func save(_ directories: [RecentDirectory]) throws(RecentDirectoriesError)
}
