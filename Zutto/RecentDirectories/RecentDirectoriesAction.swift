//
//  RecentDirectoriesAction.swift
//  Zutto
//

/// Everything that can change the recent directories, but for what follows from the
/// rest of the window: the directory in front and the list of machines.
nonisolated enum RecentDirectoriesAction: Equatable, Sendable {
    /// The file was read, or there is none or a damaged one, which is an empty list.
    ///
    /// - Parameter home: This Mac's home folder, with its links followed.
    case loaded([RecentDirectory], home: String)

    /// The file could not be read and has to stay as it is.
    case leftAlone(home: String)

    /// The person was in the directory in front for as long as it takes to be listed.
    case stayed(RecentDirectory)
}
