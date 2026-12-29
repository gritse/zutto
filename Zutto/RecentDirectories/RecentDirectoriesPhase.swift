//
//  RecentDirectoriesPhase.swift
//  Zutto
//

/// Where the window is with the file its recent directories are kept in.
nonisolated enum RecentDirectoriesPhase: Equatable, Sendable {
    /// The file was not read yet: nothing is counted or listed.
    case notRead

    /// The file was read, or there is none yet, and every change goes to it.
    case kept

    /// The file has to be left as it is, as one a newer Zutto wrote: the list holds for
    /// this run alone.
    case leftAlone
}
