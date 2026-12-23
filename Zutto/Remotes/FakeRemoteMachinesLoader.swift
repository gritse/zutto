//
//  FakeRemoteMachinesLoader.swift
//  Zutto
//

/// Stands in for the file loader in previews and tests: it reads no file, and by
/// itself lists no machine.
final class FakeRemoteMachinesLoader: RemoteMachinesLoading {
    /// What reading gives.
    var list = RemoteMachineList()

    /// Set to make reading fail.
    var error: RemoteMachinesError?

    /// Set to make a change fail.
    var editError: RemoteMachinesError?

    /// The changes that were asked for, in their order.
    private(set) var edits: [RemotesEdit] = []

    /// How many times the machines were read.
    private(set) var loadCount = 0

    func load() throws(RemoteMachinesError) -> RemoteMachineList {
        loadCount += 1

        if let error {
            throw error
        }

        return list
    }

    func edit(_ edit: RemotesEdit) throws(RemoteMachinesError) {
        edits.append(edit)

        if let editError {
            throw editError
        }

        list.machines = try edit.machines(from: list.machines)
    }
}
