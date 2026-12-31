//
//  MobileState+Push.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoPush

// What telling this phone of its machines needs of the rest of the state.

nonisolated extension MobileState {
    /// Has the keys, the server, the number on the icon and the machines' agents follow the
    /// machines, whatever happened to any of them.
    mutating func followPush() -> [MobileEffect] {
        followTap()

        return push.follow(machines.isRead ? machines.saved : nil, isThere: isThere).map(MobileEffect.push)
            + followWatchedTab().map(MobileEffect.push)
            + followAgents()
            + followLogs()
    }

    /// The message a notification came with, and the machine it is from; `nil` for one
    /// that does not open.
    func message(in envelope: PushEnvelope) -> (machine: Machine.ID, content: PushContent)? {
        guard let machine = push.shared.machine(phone: envelope.phone),
              let keys = machine.keys,
              let content = try? PushContent(opening: envelope.body, with: keys) else {
            return nil
        }

        return (Machine.ID(rawValue: machine.machine), content)
    }

    /// The machines that show the same catalog as one listed before them, each with the
    /// first of these, whichever of them is reached: one computer under two names. An agent
    /// that said no id for its catalog names none.
    var sameAs: [Machine.ID: Machine.ID] {
        var firstWith: [String: Machine.ID] = [:]
        var sameAs: [Machine.ID: Machine.ID] = [:]

        for record in machines.records {
            guard let catalog = catalog?.machines[record.id.catalog]?.mirror?.id ?? savedLists[record.id]?.catalog.id, !catalog.isEmpty else {
                continue
            }

            if let first = firstWith[catalog] {
                sameAs[record.id] = first
            } else {
                firstWith[catalog] = record.id
            }
        }

        return sameAs
    }

    /// What a machine's agent is to be told, to tell this phone when a program there needs
    /// the person; `nil` while nobody wants to be told, and for a machine that is more than the
    /// server takes. Which name of a machine that is listed twice is told is not asked here
    /// (`teller`).
    ///
    /// It does not wait for the server: until that knows the address, the agent hears so and
    /// keeps the phone. Whether an agent was told the same is known without making this
    /// (`PushAgent.Word`): the public key in it is worked out anew each time.
    func subscription(of id: Machine.ID) -> CatalogPush? {
        guard push.isOn, push.areKeysKept,
              let machine = push.shared.machines.first(where: { $0.machine == id.rawValue }),
              let recipient = machine.keys?.recipient else {
            return nil
        }

        return CatalogPush(
            phone: machine.phone.uuidString,
            name: CatalogLimits.kept(push.phoneName, bytes: 96),
            endpoint: push.messages.absoluteString,
            address: machine.address.text,
            scheme: CatalogPush.hpkeP384,
            key: recipient.publicKeyBytes.base64URL,
            secret: machine.secret.text,
            states: push.states,
            rules: push.usedRules
        )
    }
}
