//
//  RecentDirectoriesError.swift
//  Zutto
//

/// What can go wrong with the file of the recent directories.
nonisolated enum RecentDirectoriesError: Error, Equatable {
    /// The file is damaged: its content is no list of directories. The next change
    /// replaces it.
    case unreadable(reason: String)

    /// There is a file that this run must leave alone: a newer Zutto wrote it, or it
    /// cannot be opened right now.
    case inaccessible(reason: String)

    /// The file could not be written.
    case unwritable(reason: String)

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .unreadable(let reason): "The recent directories could not be read: \(reason)"
        case .inaccessible(let reason): "The file of the recent directories is left as it is: \(reason)"
        case .unwritable(let reason): "The recent directories could not be saved: \(reason)"
        }
    }
}
