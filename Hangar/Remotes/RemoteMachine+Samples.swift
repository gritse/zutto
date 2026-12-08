//
//  RemoteMachine+Samples.swift
//  Hangar
//

// Ready-made machines for previews and tests, so that neither builds them by hand.
//
// Not inside `#if DEBUG`: previews are compiled in release builds too, and one that
// used a sample would not build there.

nonisolated extension RemoteMachine {
    /// A machine as `remotes.json` would list it.
    ///
    /// - Parameter destination: Where `ssh` connects. It has to be one that passes the
    ///   check: a sample with a destination that does not is a mistake in the test or
    ///   the preview that asks for it, and stops it.
    static func sample(
        name: String = "Playground",
        destination: String = "playground",
        isEnabled: Bool = true,
        kind: RemoteMachineKind = .linux
    ) -> RemoteMachine {
        guard let destination = try? RemoteDestination(destination) else {
            preconditionFailure("A sample machine needs a destination that passes the check.")
        }

        return RemoteMachine(name: name, destination: destination, isEnabled: isEnabled, kind: kind)
    }
}

nonisolated extension RemoteMachine {
    /// A Mac with Hangar, as `remotes.json` lists it with `"kind": "mac"`.
    static func sampleMac(name: String = "Work", destination: String = "work-mac", isEnabled: Bool = true) -> RemoteMachine {
        sample(name: name, destination: destination, isEnabled: isEnabled, kind: .mac)
    }
}
