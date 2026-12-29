//
//  RecentDirectoriesReducer.swift
//  Zutto
//

/// Applies an action to the recent directories. The workspaces reducer hands these
/// actions on to it, and tells it what is in front of the person and which machines are
/// listed after every action that may have changed them
/// (`RecentDirectoriesState.follow(front:)`, `followMachines(from:to:)`).
///
/// - Returns: The effects, the directory the person chose to start a workspace in, which
///   is for the window to make, and the one that was listed because they stayed in it.
@discardableResult
nonisolated func recentDirectoriesReduce(
    recents: inout RecentDirectoriesState,
    action: RecentDirectoriesAction
) -> (effects: [RecentDirectoriesEffect], chosen: RecentDirectory?, listed: RecentDirectory?) {
    var effects: [RecentDirectoriesEffect] = []
    var chosen: RecentDirectory?
    var listed: RecentDirectory?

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

    case .leftAlone(let home):
        recents.home = home
        recents.phase = .leftAlone

    case .stayed(let directory):
        guard recents.isCounting, recents.front == directory else {
            break
        }

        recents.isCounting = false
        effects = recents.note(directory)
        listed = directory

    case .chosen(let directory):
        chosen = directory

    case .notThere(let directory):
        effects = recents.drop(directory)

    case .chooseRequested:
        recents.isChoosing = true

    case .chooserClosed:
        recents.isChoosing = false

    case .picked(let path):
        effects = [.resolve(path: path)]

    case .cleared:
        effects = recents.clear()
    }

    return (effects, chosen, listed)
}
