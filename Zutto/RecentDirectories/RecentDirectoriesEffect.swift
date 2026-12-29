//
//  RecentDirectoriesEffect.swift
//  Zutto
//

/// Side effects of the recent directories, which `RecentDirectoriesHandler` carries out.
nonisolated enum RecentDirectoriesEffect: Equatable, Sendable {
    /// Read the file.
    case load

    /// Write the directories to the file.
    case save([RecentDirectory])

    /// Count the time in this directory from now on, on top of what was counted in it
    /// before, and answer with `stayed` once it is enough. Another one that is being
    /// counted is stopped.
    case count(RecentDirectory)

    /// Stop counting, and remember what was counted.
    case stopCounting

    /// Forget what was counted in this directory.
    case forgetStay(in: RecentDirectory)

    /// Forget what was counted in every directory.
    case forgetStays

    /// Follow the links of a path the person chose in the panel, and answer with `chosen`.
    case resolve(path: String)

    /// Look whether a directory of this Mac is there, and answer with `notThere` when it
    /// is not: for a shell of the old view, which no agent tells about.
    case lookFor(RecentDirectory)
}
