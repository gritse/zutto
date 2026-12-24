//
//  MachineRecord.swift
//  ZuttoEngine
//

/// A machine as the person entered it, and as it is kept.
nonisolated struct MachineRecord: Equatable, Sendable {
    let id: Machine.ID
    var name: String
    var host: String
    var port: Int
    var user: String
    var system: MachineSystem

    /// Where its SSH server is, which is what a host key is kept for.
    var place: HostPlace {
        HostPlace(host: host, port: port)
    }

    /// Whether logging in to this one is logging in to the other: at the same place,
    /// as the same user.
    func isReachedAs(_ other: MachineRecord) -> Bool {
        place == other.place && user == other.user
    }
}

extension MachineRecord {
    /// A machine as its object says it.
    @MainActor init(_ machine: Machine) {
        self.init(id: machine.id, name: machine.name, host: machine.host, port: machine.port, user: machine.user, system: machine.system)
    }
}
