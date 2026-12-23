//
//  RemoteMachinesLoading.swift
//  Zutto
//

/// Reads and changes the remote machines the person listed, wherever the list is kept.
protocol RemoteMachinesLoading {
    /// The machines, and what was left out of the list. With no list there are no
    /// machines, and that is no failure.
    ///
    /// - Throws: When there is a list and none of it can be read.
    func load() throws(RemoteMachinesError) -> RemoteMachineList

    /// Changes one machine in the list, which is read anew for it. A change that changes
    /// nothing writes nothing.
    ///
    /// - Throws: Why it was not made. The list is then as it was.
    func edit(_ edit: RemotesEdit) throws(RemoteMachinesError)
}
