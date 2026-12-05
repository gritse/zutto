//
//  RemoteMachinesLoading.swift
//  Hangar
//

/// Reads the remote machines the person listed, from wherever the list is kept.
protocol RemoteMachinesLoading {
    /// The machines, and what was left out of the list. With no list there are no
    /// machines, and that is no failure.
    ///
    /// - Throws: When there is a list and none of it can be read.
    func load() throws(RemoteMachinesError) -> RemoteMachineList
}
