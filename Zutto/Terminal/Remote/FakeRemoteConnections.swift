//
//  FakeRemoteConnections.swift
//  Zutto
//

/// Stands in for the connections to the machines in tests, in previews and in the app
/// while it hosts the unit tests: it runs no `ssh`, records what it was asked, and can
/// be told that a machine is not reached. It stops the program when a connection is
/// put in doubt off the main actor, which the compiler does not check everywhere: the
/// live one keeps its connections there, unguarded.
final class FakeRemoteConnections: RemoteConnecting {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case whenOpen(RemoteMachine)
        case doubt(RemoteMachine)
        case replace(RemoteMachine)
        case disconnect(RemoteMachine)
        case disconnectAll
        case loginCommand(RemoteMachine)
        case stage([PastedImage], RemoteMachine)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// Why no connection can be made, to the machines of these names.
    var failures: [RemoteMachine.ID: SessionLaunchError] = [:]

    /// Why the images sent to the machines of these names are not kept there.
    var stagingFailures: [RemoteMachine.ID: ImageStagingError] = [:]

    /// Awaited before a connection is said to be open, so that a test can hold one.
    var beforeOpening: () async -> Void = {}

    /// How many times a connection was said to be open, or not to be.
    private(set) var answered = 0

    func whenOpen(to machine: RemoteMachine) async -> SessionLaunchError? {
        calls.append(.whenOpen(machine))

        await beforeOpening()

        answered += 1

        return failures[machine.id]
    }

    func doubt(_ machine: RemoteMachine) {
        MainActor.preconditionIsolated("A connection is put in doubt on the main actor")

        calls.append(.doubt(machine))
    }

    func replace(_ machine: RemoteMachine) {
        MainActor.preconditionIsolated("A connection is replaced on the main actor")

        calls.append(.replace(machine))
    }

    /// Which connection the fake says there is, by the machine's name.
    var numbers: [RemoteMachine.ID: Int] = [:]

    func number(of machine: RemoteMachine) -> Int? {
        numbers[machine.id]
    }

    func disconnect(from machine: RemoteMachine) {
        calls.append(.disconnect(machine))
    }

    func disconnectAll() {
        calls.append(.disconnectAll)
    }

    /// The line the fake hands out names the machine, so that a test sees which
    /// machine's line was entered.
    func loginCommand(for machine: RemoteMachine) -> String {
        calls.append(.loginCommand(machine))

        return "ssh -- '\(machine.name)'"
    }

    /// The paths the fake hands out name the machine and how many images it kept.
    func stage(_ images: [PastedImage], on machine: RemoteMachine) async throws(ImageStagingError) -> [String] {
        calls.append(.stage(images, machine))

        await beforeStaging()

        if let failure = stagingFailures[machine.id] {
            throw failure
        }

        return images.map { image in
            kept += 1

            return "/tmp/zutto-images-501/\(machine.name)-\(kept).\(image.fileExtension)"
        }
    }

    /// How many images the fake kept.
    private var kept = 0

    /// Awaited before images are kept, so that a test can hold an upload.
    var beforeStaging: () async -> Void = {}
}
