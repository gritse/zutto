//
//  WorkspacesState+RecentDirectoryMenu.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension WorkspacesState {
    /// How many recent directories a menu shows.
    static let recentDirectoriesShown = 5

    /// The recent directories the "+" and the File menu show, the last one first. Those
    /// of a machine that is switched off are hidden, and leave their places to others;
    /// those of one that is not reached now are greyed out.
    var recentDirectoryItems: [RecentDirectoryItem] {
        let offered = Set(machinesOffered.map(\.name))
        let shown = Array(
            recentDirectories.entries
                .filter { $0.machine.map(offered.contains) ?? true }
                .prefix(Self.recentDirectoriesShown)
        )

        return zip(shown, RecentDirectoryItem.titles(of: shown)).map { directory, title in
            RecentDirectoryItem(
                directory: directory,
                title: title,
                isEnabled: takesAWorkspace(on: SidebarSection.ID(machine: directory.machine))
            )
        }
    }

    /// Whether the person can be asked for a directory on this Mac now: a workspace can
    /// be made here, and the window shows no other sheet or alert.
    var canChooseDirectory: Bool {
        takesAWorkspace(on: .thisMac) && !isAskingSomething
    }

    /// Looks where the shells started that were asked for in a listed directory. One that
    /// is at home instead says that the directory is gone, as the agent starts a shell
    /// there then, and the directory leaves the list.
    ///
    /// Only what the agent's look found counts (`facts`), the first one there is, however
    /// late it comes: a new tab has the directory it was asked for until then. Nothing
    /// else is compared, as a path with a link in it reads otherwise once a shell is there.
    mutating func settleAwaitedDirectories() -> [WorkspacesEffect] {
        var effects: [RecentDirectoriesEffect] = []

        for (id, directory) in recentDirectories.awaited {
            guard let workspace = workspaces[id: id.workspace], let machine = catalogMachine(of: workspace),
                  let session = workspace.tabs[id: id]?.relay?.session?.name else {
                recentDirectories.awaited[id] = nil

                continue
            }

            guard let start = catalog.machines[machine]?.facts[session]?.directory else {
                continue
            }

            recentDirectories.awaited[id] = nil

            if start != directory.path, recentDirectories.isHome(RecentDirectory(machine: directory.machine, path: start)) {
                effects += recentDirectories.drop(directory)
            }
        }

        return effects.map(WorkspacesEffect.recentDirectories)
    }
}
