//
//  InMemoryRecentDirectoriesStore.swift
//  Zutto
//

/// Stands in for the file in previews and tests: it keeps the recent directories in
/// memory and touches no file.
final class InMemoryRecentDirectoriesStore: RecentDirectoriesStoring {
    /// One thing the store was asked to do.
    enum Call: Equatable {
        case load
        case save([RecentDirectory])
    }

    let home: String

    /// What `load` returns. Saving replaces it.
    var directories: [RecentDirectory]

    /// Set to make `load` and `save` fail.
    var error: RecentDirectoriesError?

    /// Everything the store was asked to do, in order, whether it worked or failed.
    private(set) var calls: [Call] = []

    init(directories: [RecentDirectory] = [], home: String = "/Users/me") {
        self.directories = directories
        self.home = home
    }

    func load() throws(RecentDirectoriesError) -> [RecentDirectory] {
        calls.append(.load)

        if let error {
            throw error
        }

        return directories
    }

    func save(_ directories: [RecentDirectory]) throws(RecentDirectoriesError) {
        calls.append(.save(directories))

        if let error {
            throw error
        }

        self.directories = directories
    }
}
