//
//  RemoteMachinesError.swift
//  Zutto
//

import Foundation

/// What can go wrong with `remotes.json` as a whole. A machine in it that cannot be
/// read is not an error: it is left out, and told as a `RemoteMachineProblem`.
nonisolated enum RemoteMachinesError: Error, Equatable {
    /// The file is not what a list of machines is written as: it is not JSON, its top
    /// is not an object, or `machines` in it is not a list.
    case unreadable(reason: String)

    /// The file is there and cannot be opened.
    case inaccessible(reason: String)

    /// The change was not made. The file is as it was.
    case unwritable(reason: String)

    /// The change cannot be made with everything else in the file left as it is.
    static let cannotEdit = RemoteMachinesError.unwritable(
        reason: String(localized: "Zutto could not make this change and leave the rest of the file as it is. Change it with a text editor, then choose Reload Configuration.")
    )

    /// The failure in words for the person who asked for a change of the file: also what to
    /// do about a file that cannot be read.
    var messageOfAChange: String {
        guard case .unreadable = self else {
            return message
        }

        // What the reader says ends with a full stop or without one.
        let sentence = message.hasSuffix(".") ? message : message + "."

        return String(localized: "\(sentence) Put it right with a text editor, and the change can be made.")
    }

    /// The failure in words, for the person, where the window shows it, and for the log.
    var message: String {
        switch self {
        case .unreadable(let reason): String(localized: "remotes.json could not be read: \(reason)")
        case .inaccessible(let reason): String(localized: "remotes.json could not be opened: \(reason)")
        case .unwritable(let reason): String(localized: "remotes.json could not be changed: \(reason)")
        }
    }
}

nonisolated extension RemoteMachinesError {
    /// Why the file could not be changed, from what changes Zutto's files.
    init(_ error: ConfigFileError) {
        switch error {
        case .unreadable(let reason): self = .inaccessible(reason: reason)
        case .unwritable(let reason), .notOpened(let reason): self = .unwritable(reason: reason)
        case .danglingLink, .noEditor: self = .unwritable(reason: error.message)
        }
    }
}
