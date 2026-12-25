//
//  PhoneConnections+Agreeing.swift
//  ZuttoEngine
//

internal import ZuttoSSH

// The state says where the engine is with each connection, and the connections are
// what is there. A test asks after every action whether the two say the same.

extension PhoneConnections {
    /// Where the connections and what the state says of them differ, each in a few
    /// words; nothing when they agree.
    ///
    /// - Parameter machines: The machines as they are listed, which each connection
    ///   is kept for as it is reached now.
    func disagreements(with state: ConnectionsState, machines: [MachineRecord], isThere: Bool) -> [String] {
        var found: [String] = []

        if state.records.count != kept.count {
            found.append("the state has \(state.records.count) connections, and \(kept.count) are kept")
        }

        for (machine, record) in state.records {
            guard let connection = kept[record.number], connection.request.machine == machine else {
                found.append("connection \(record.number) is in the state and not kept for its machine")

                continue
            }

            let name = "connection \(record.number)"

            if connection.isOver {
                found.append("\(name) is in the state, and is over")
            }

            let listed = machines.first { $0.id == machine }
            let request = connection.request

            if listed?.host != request.host || listed?.port != request.port || listed?.user != request.user {
                found.append("\(name) is not kept for its machine as that is reached now")
            }

            if connection.isThere != isThere {
                found.append("\(name) takes the app to be \(connection.isThere ? "there" : "away")")
            }

            if (connection.trying != nil) != (record.phase == .trying) {
                found.append("\(name) is \(record.phase) in the state, and a try is \(connection.trying == nil ? "not " : "")under way")
            }

            if (connection.holding != nil) != record.phase.hasLink {
                found.append("\(name) is \(record.phase) in the state, and a link is \(connection.holding == nil ? "not " : "")there")
            }

            if (connection.holding?.proving != nil) != (record.phase == .doubted) {
                found.append("\(name) is \(record.phase) in the state, and a proof is \(connection.holding?.proving == nil ? "not " : "")under way")
            }

            if connection.heldBackUntil != record.heldBackUntil {
                found.append("\(name) is held back until another moment than the state says")
            }

            if connection.kept != record.waitsFor {
                found.append("\(name) keeps another trouble than the state says it waits for")
            }

            if case .failed(let trouble) = record.phase, trouble.waitsForThePerson, connection.kept != trouble {
                found.append("\(name) waits for the person in the state, and does not keep that trouble")
            }

            if connection.holding != nil, connection.notRun != record.notRun {
                found.append("\(name) says another program not run than the state")
            }
        }

        return found
    }
}
