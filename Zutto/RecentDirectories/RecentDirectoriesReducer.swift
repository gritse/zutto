//
//  RecentDirectoriesReducer.swift
//  Zutto
//

/// Applies an action to the recent directories. The workspaces reducer hands these
/// actions on to it, and tells it what is in front of the person and which machines are
/// listed after every action that may have changed them
/// (`RecentDirectoriesState.follow(front:)`, `followMachines(from:to:)`).
@discardableResult
nonisolated func recentDirectoriesReduce(
    recents: inout RecentDirectoriesState,
    action: RecentDirectoriesAction
) -> [RecentDirectoriesEffect] {
    switch action {
    case .loaded(let directories, let home):
        recents.home = home
        recents.phase = .kept
        recents.entries = []

        // The file may have been written by hand.
        for directory in directories where !recents.isLeftOut(directory) && !recents.entries.contains(directory) {
            recents.entries.append(directory)
        }

        recents.entries = Array(recents.entries.prefix(RecentDirectoriesState.keptAtMost))

        return []

    case .leftAlone(let home):
        recents.home = home
        recents.phase = .leftAlone

        return []

    case .stayed(let directory):
        guard recents.isCounting, recents.front == directory else {
            return []
        }

        recents.isCounting = false

        return recents.note(directory)
    }
}
