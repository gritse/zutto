//
//  SSHCutOff.swift
//  Zutto
//

/// Why a program was cut off from this side while it may well run on.
public enum SSHCutOff: Equatable, Sendable {
    /// Its connection ended under it.
    case linkEnded(SSHLinkEnd)

    /// Bytes that were sent to it could not be handed to the connection, which may be
    /// as good as before: the kind of error the SSH library said, and nothing of what
    /// it carried. They did not arrive, so the program was ended here and not left
    /// with a hole in its input.
    case writeFailed(String)

    /// Bytes that were sent to it did not leave within `SSHLimits.write`: the
    /// program does not read, or the network carries nothing.
    case writeStuck
}
