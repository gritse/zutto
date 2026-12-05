//
//  RemoteMachinesError.swift
//  Hangar
//

/// What can go wrong with `remotes.json` as a whole. A machine in it that cannot be
/// read is not an error: it is left out, and told as a `RemoteMachineProblem`.
nonisolated enum RemoteMachinesError: Error, Equatable {
    /// The file is not what a list of machines is written as: it is not JSON, its top
    /// is not an object, or `machines` in it is not a list.
    case unreadable(reason: String)

    /// The file is there and cannot be opened.
    case inaccessible(reason: String)

    /// The failure in words, for the state and the log.
    var message: String {
        switch self {
        case .unreadable(let reason): "remotes.json could not be read: \(reason)"
        case .inaccessible(let reason): "remotes.json could not be opened: \(reason)"
        }
    }
}
