//
//  RemoteEnding.swift
//  Zutto
//

/// How a command that was run on another machine through `ssh` ended, as far as this
/// Mac saw it. What that means for a tab is `RemoteStatus`'s to say.
public nonisolated enum RemoteEnding: Equatable, Sendable {
    /// `ssh` exited with this status: the command's own, the machine's shell's, or
    /// `ssh`'s.
    case exited(Int32)

    /// A signal ended `ssh`, or it did not end in time and was ended.
    case cutShort

    /// It is not known how it ended: nothing said so in time.
    case unknown
}
