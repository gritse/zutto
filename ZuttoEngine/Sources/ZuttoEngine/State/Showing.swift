//
//  Showing.swift
//  ZuttoEngine
//

/// Writes into the store's objects what the state shows, and only what differs from
/// what they say already: so a property tells whoever read it when its value changed,
/// and nobody otherwise. The objects are written nowhere else.
///
/// For one id it hands out one object in the whole run. A machine that went is out
/// of the list at once, and its object keeps what it said last.
final class Showing {
    /// What the objects say now.
    private var shown = Shown()

    /// The objects of the machines that are listed.
    private var objects: [Machine.ID: Machine] = [:]

    func show(_ state: MobileState, in store: ZuttoStore) {
        let next = Shown(state)

        guard next != shown else {
            return
        }

        if next.storage != shown.storage {
            store.storage = next.storage
        }

        if next.phoneKey != shown.phoneKey {
            store.phoneKey = next.phoneKey
        }

        for id in next.order {
            guard let machine = next.machines[id] else {
                continue
            }

            if let object = objects[id] {
                write(machine, into: object, whichSays: shown.machines[id])
            } else {
                objects[id] = Machine(id: id, showing: machine)
            }
        }

        if next.order != shown.order {
            store.machines = next.order.compactMap { objects[$0] }
            objects = objects.filter { next.machines[$0.key] != nil }
        }

        shown = next
    }

    private func write(_ next: MachineShown, into object: Machine, whichSays old: MachineShown?) {
        guard next != old else {
            return
        }

        if next.name != old?.name {
            object.name = next.name
        }

        if next.host != old?.host {
            object.host = next.host
        }

        if next.port != old?.port {
            object.port = next.port
        }

        if next.user != old?.user {
            object.user = next.user
        }

        if next.system != old?.system {
            object.system = next.system
        }

        if next.standing != old?.standing {
            object.standing = next.standing
        }

        if next.hostKey != old?.hostKey {
            object.hostKey = next.hostKey
        }

        if next.hostKeyQuestion != old?.hostKeyQuestion {
            object.hostKeyQuestion = next.hostKeyQuestion
        }

        if next.changedHostKey != old?.changedHostKey {
            object.changedHostKey = next.changedHostKey
        }

        if next.agentVersion != old?.agentVersion {
            object.agentVersion = next.agentVersion
        }

        if next.endsAtLogout != old?.endsAtLogout {
            object.endsAtLogout = next.endsAtLogout
        }

        if next.connection != old?.connection {
            object.connectionShown = next.connection
        }
    }
}
