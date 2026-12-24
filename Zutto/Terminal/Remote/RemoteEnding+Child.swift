//
//  RemoteEnding+Child.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension RemoteEnding {
    /// How the `ssh` that carried a connection ended, and what it complained of,
    /// once the connection is over. Its end follows the connection's within a
    /// moment. Should it not, within this long, nothing is known of it.
    static func of(_ child: SessionChild, within limit: Duration) async -> (how: RemoteEnding, said: String) {
        let ended = await TimeLimit.result(within: limit) {
            (await child.ended.value, await child.complaints.value)
        }

        switch ended {
        case .some((.exited(let status), let said)):
            return (.exited(status), said)

        case .some((.signalled, let said)):
            return (.cutShort, said)

        case nil:
            return (.unknown, "")
        }
    }
}
