//
//  FakeRemoteConnections.swift
//  Hangar
//

/// Stands in for the connections to the machines in tests, in previews and in the app
/// while it hosts the unit tests: it runs no `ssh`, records what it was asked, and can
/// be told that a machine is not reached.
final class FakeRemoteConnections: RemoteConnecting {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case whenOpen(RemoteMachine)
        case doubt(RemoteMachine)
        case disconnect(RemoteMachine)
        case disconnectAll
        case loginCommand(RemoteMachine)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// Why no connection can be made, to the machines of these names.
    var failures: [RemoteMachine.ID: SessionLaunchError] = [:]

    func whenOpen(to machine: RemoteMachine) async -> SessionLaunchError? {
        calls.append(.whenOpen(machine))

        return failures[machine.id]
    }

    func doubt(_ machine: RemoteMachine) {
        calls.append(.doubt(machine))
    }

    func disconnect(from machine: RemoteMachine) {
        calls.append(.disconnect(machine))
    }

    /// The line the fake hands out names the machine, so that a test sees which
    /// machine's line was entered.
    func disconnectAll() {
        calls.append(.disconnectAll)
    }

    func loginCommand(for machine: RemoteMachine) -> String {
        calls.append(.loginCommand(machine))

        return "ssh -- '\(machine.name)'"
    }
}
