//
//  PushMade.swift
//  ZuttoEngine
//

internal import ZuttoPush

/// What was made of what was to be made (`PushMaking`).
nonisolated struct PushMade: Equatable, Sendable {
    var device: PushShared.Device?
    var addresses: [Machine.ID: PushSecret] = [:]
    var machines: [PushShared.Machine] = []
}

nonisolated extension PushMade {
    /// Makes what is to be made of what these hand out, which is the only thing about it that
    /// is random.
    init(_ making: PushMaking, device: () -> PushShared.Device, address: () -> PushSecret, keys: () -> PushKeys) {
        self.device = making.device ? device() : nil
        addresses = making.addresses.reduce(into: [:]) { $0[$1] = address() }

        machines = making.machines.map { record in
            let own = keys()

            return PushShared.Machine(
                machine: record.id.rawValue,
                name: record.name,
                reached: record.login.mark(for: own.phone),
                address: address(),
                keys: own
            )
        }
    }
}
