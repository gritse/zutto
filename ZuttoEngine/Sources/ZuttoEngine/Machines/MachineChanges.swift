//
//  MachineChanges.swift
//  ZuttoEngine
//

/// What the machines' reducer hands back for the connections to follow.
nonisolated struct MachineChanges: Equatable, Sendable {
    /// The machines that are new, or are reached elsewhere or as another user now:
    /// each gets a connection of its own, in place of the one it had.
    var toConnect: [Machine.ID] = []

    /// The machines that went.
    var gone: [Machine.ID] = []

    /// What happened to this phone's key, if anything.
    var key: KeyChange?

    enum KeyChange: Equatable, Sendable {
        /// It is known now whether there is a key: the machines that waited for that go on.
        case settled

        /// Another key is being made: no login with the one before is of use any more.
        case renewed
    }
}
