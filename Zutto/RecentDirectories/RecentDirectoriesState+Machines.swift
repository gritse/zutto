//
//  RecentDirectoriesState+Machines.swift
//  Zutto
//

nonisolated extension RecentDirectoriesState {
    /// Follows the list of machines: a machine that was renamed takes its directories
    /// along, and those of a machine the list does not have go. One that is switched off
    /// is still in the list.
    ///
    /// Nothing goes while the list was read without a machine that is written wrongly in
    /// it, or could not be read at all, when the machines are those of before: a slip in
    /// the file is no reason to forget anything.
    ///
    /// - Parameters:
    ///   - before: The machines the list had before.
    ///   - remotes: What the window knows of the machines now.
    mutating func followMachines(from before: [RemoteMachine], to remotes: RemotesState) -> [RecentDirectoriesEffect] {
        guard phase != .notRead, remotes.failure == nil else {
            return []
        }

        let renamed = Self.renamed(from: before, to: remotes.machines)
        let keepsUnlisted = remotes.problems.contains(where: \.leavesOutAMachine)
        let names = Set(remotes.machines.map(\.name))
        var followed: [RecentDirectory] = []

        for entry in entries {
            var entry = entry

            if let machine = entry.machine {
                entry.machine = renamed[machine] ?? machine
            }

            let isListed = entry.machine.map(names.contains) ?? true

            guard isListed || keepsUnlisted, !followed.contains(entry) else {
                continue
            }

            followed.append(entry)
        }

        return followed == entries ? [] : change(to: followed)
    }

    /// The machines that got another name, by the one they had. The list does not say
    /// that a machine was renamed: one that is gone and the only new one that is reached
    /// at the same place are taken for the same. So a machine whose destination or kind
    /// changed with its name is another, and so is one that was renamed in the file while
    /// Zutto was not running.
    private static func renamed(from before: [RemoteMachine], to after: [RemoteMachine]) -> [RemoteMachine.ID: RemoteMachine.ID] {
        let gone = before.filter { old in !after.contains { $0.name == old.name } }
        let new = after.filter { machine in !before.contains { $0.name == machine.name } }
        var names: [RemoteMachine.ID: RemoteMachine.ID] = [:]

        for old in gone {
            let candidates = new.filter { $0.isReached(as: old) }

            if let only = candidates.first, candidates.count == 1, gone.count(where: { $0.isReached(as: old) }) == 1 {
                names[old.name] = only.name
            }
        }

        return names
    }
}

private nonisolated extension RemoteMachine {
    /// Whether this machine is reached at the same place and in the same way as another.
    func isReached(as other: RemoteMachine) -> Bool {
        destination == other.destination && kind == other.kind
    }
}
