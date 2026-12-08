//
//  RemoteEnding.swift
//  Hangar
//

import HangarRelay

/// How a command that was run on another machine through `ssh` ended, as far as this
/// Mac saw it. What that means for a tab is `RemoteStatus`'s to say.
nonisolated enum RemoteEnding: Equatable, Sendable {
    /// `ssh` exited with this status: the command's own, the machine's shell's, or
    /// `ssh`'s.
    case exited(Int32)

    /// A signal ended `ssh`, or it did not end in time and was ended.
    case cutShort

    /// It is not known how it ended: nothing said so in time.
    case unknown
}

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
