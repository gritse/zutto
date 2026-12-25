//
//  StandBy.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Why whoever asked for a machine's connection was told at once that there is none,
/// when nothing is wrong with the machine: the engine itself keeps the connection
/// from being made, and knows when it will not any more. The shared library has one
/// word for a connection that could not be made, so each of these would read there
/// as a machine not reached, be tried again after waits that grow, and cost the
/// person what they asked of the machine. So none is told as a trouble: the try that
/// was asked for is owed, and made when the reason is over.
nonisolated enum StandBy: String, Equatable, Sendable {
    /// The app is left: until it is back.
    case away

    /// The machine's record changed or went, and this was its connection before:
    /// whoever still asks belongs to what is over.
    case over = "connectionOver"

    /// It is not known yet whether this phone has a key: until the keychain says.
    case keyAwaited = "phoneKeyAwaited"

    /// The machine is held back (`ConnectionRecord.heldBackUntil`): until that
    /// moment.
    case heldBack

    /// What whoever asks is told, in the shared library's words.
    var failure: SessionLaunchError {
        .hostNotReached(reason: rawValue)
    }

    /// The reason this failure is, when the engine made it for one.
    init?(_ failure: SessionLaunchError) {
        guard case .hostNotReached(let reason) = failure, let known = StandBy(rawValue: reason) else {
            return nil
        }

        self = known
    }
}
