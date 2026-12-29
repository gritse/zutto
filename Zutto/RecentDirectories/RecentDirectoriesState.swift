//
//  RecentDirectoriesState.swift
//  Zutto
//

/// The directories the person worked in lately, in which the "+" and the File menu
/// offer to start a workspace.
///
/// A directory is listed once a tab in it was in front of the person for a while
/// (`RecentDirectoriesHandler.usualStay`), over one visit or several. The state only
/// says which directory is in front and whether time in it counts: the handler has the
/// clock.
nonisolated struct RecentDirectoriesState: Equatable, Sendable {
    /// How many directories are kept: more than are shown, so that others move up when
    /// some are gone or their machine is switched off.
    static let keptAtMost = 50

    /// Where the window is with the file.
    var phase = RecentDirectoriesPhase.notRead

    /// This Mac's home folder, with its links followed, once the file was read.
    var home: String?

    /// The directories, the one the person was in last first.
    var entries: [RecentDirectory] = []

    /// The directory in front of the person, as it was last followed (`follow(front:)`).
    var front: RecentDirectory?

    /// Whether the time in the directory in front is being counted.
    var isCounting = false

    /// The listed directories a workspace was just asked for in, by its tab, until the
    /// agent says where the shell started (`settleAwaitedDirectories`).
    var awaited: [WorkspaceTab.ID: RecentDirectory] = [:]

    /// Whether the panel that asks for a directory on this Mac is up.
    var isChoosing = false

    /// Whether a directory is never listed: the home folder of its machine, where a new
    /// workspace starts anyway, and the top of the disk.
    func isLeftOut(_ directory: RecentDirectory) -> Bool {
        directory.path == "/" || !directory.path.hasPrefix("/") || isHome(directory)
    }

    /// Whether a directory is the home folder of its machine, as far as is known.
    func isHome(_ directory: RecentDirectory) -> Bool {
        HomeFolders.isHome(directory, thisMacs: home)
    }

    /// Lists a directory first, and forgets the last ones beyond `keptAtMost`.
    mutating func note(_ directory: RecentDirectory) -> [RecentDirectoriesEffect] {
        guard !isLeftOut(directory), entries.first != directory else {
            return []
        }

        var noted = entries.filter { $0 != directory }

        noted.insert(directory, at: 0)

        return change(to: Array(noted.prefix(Self.keptAtMost)))
    }

    /// Lists a directory the person chose first, whatever time they spent in it before,
    /// which counts for nothing from here on: it moves up again after a whole stay.
    mutating func noteChosen(_ directory: RecentDirectory) -> [RecentDirectoriesEffect] {
        var effects = note(directory)

        if isCounting, front == directory {
            isCounting = false
            effects.append(.stopCounting)
        }

        return effects + [.forgetStay(in: directory)]
    }

    /// Takes a directory that is gone out of the list.
    mutating func drop(_ directory: RecentDirectory) -> [RecentDirectoriesEffect] {
        guard entries.contains(directory) else {
            return []
        }

        return change(to: entries.filter { $0 != directory })
    }

    /// Empties the list. The directory in front is not listed again until the person left
    /// it and stayed in it again, so what was counted so far is forgotten.
    mutating func clear() -> [RecentDirectoriesEffect] {
        let stopping: [RecentDirectoriesEffect] = isCounting ? [.stopCounting] : []

        isCounting = false

        return stopping + [.forgetStays] + change(to: [])
    }

    /// Follows which directory is in front of the person now, or `nil` for none: the
    /// time in it counts from here on, unless it is left out or listed first already.
    /// While the same one stays in front, nothing changes, so that a list that was
    /// cleared does not take it back until the person left it.
    mutating func follow(front: RecentDirectory?) -> [RecentDirectoriesEffect] {
        guard phase != .notRead, front != self.front else {
            return []
        }

        let wasCounting = isCounting

        self.front = front
        isCounting = false

        guard let front, !isLeftOut(front), entries.first != front else {
            return wasCounting ? [.stopCounting] : []
        }

        isCounting = true

        return [.count(front)]
    }

    /// Puts a changed list in place, and has it written unless the file is left alone.
    mutating func change(to entries: [RecentDirectory]) -> [RecentDirectoriesEffect] {
        self.entries = entries

        return phase == .kept ? [.save(entries)] : []
    }
}
