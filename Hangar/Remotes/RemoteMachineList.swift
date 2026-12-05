//
//  RemoteMachineList.swift
//  Hangar
//

/// What reading `remotes.json` gives: the machines in it, and what was left out.
nonisolated struct RemoteMachineList: Equatable, Sendable {
    /// The machines in the order the file lists them, which is the order they are
    /// shown in. Those the person switched off are among them.
    var machines: [RemoteMachine] = []

    /// What was left out of the file, in the order it was come across.
    var problems: [RemoteMachineProblem] = []
}
