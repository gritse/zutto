//
//  RemoteMachineProblem.swift
//  Hangar
//

/// Something in `remotes.json` that was left out when the file was read. The rest of
/// the file was still read.
///
/// A machine is told by its position in the list, counted from 1, as long as it has no
/// name it can be told by.
nonisolated enum RemoteMachineProblem: Equatable, Sendable {
    /// A field Hangar does not know: a typing mistake, such as `enable`, or one a newer
    /// Hangar reads. What it is a field of was still read.
    ///
    /// - Parameter position: Which machine the field is in, or `nil` for a field at the
    ///   top of the file.
    case unknownField(String, position: Int?)

    /// An entry of the list that is no machine: it is not an object, a field it needs
    /// is missing or has the wrong kind of value, or its name is not one a machine can have.
    ///
    /// - Parameter reason: What is wrong with it, worded to follow "which".
    case unreadableEntry(position: Int, reason: String)

    /// A machine whose destination did not pass the check.
    case badDestination(machine: String, RemoteDestination.Rejection)

    /// A machine named as an earlier one in the list is. The earlier one was kept.
    case duplicateName(String)

    /// What was left out, in words that follow "Ignored in remotes.json:" in the log.
    var message: String {
        switch self {
        case .unknownField(let field, nil):
            "the field \"\(field)\" at the top of the file, which Hangar does not know"

        case .unknownField(let field, let position?):
            "the field \"\(field)\" of machine \(position), which Hangar does not know"

        case .unreadableEntry(let position, let reason):
            "machine \(position), which \(reason)"

        case .badDestination(let machine, .empty):
            "the machine \"\(machine)\", whose destination is empty"

        case .badDestination(let machine, .startsWithDash):
            "the machine \"\(machine)\", whose destination starts with \"-\" and would be an option to ssh"

        case .badDestination(let machine, .hasWhitespace):
            "the machine \"\(machine)\", whose destination has a blank or a control character in it"

        case .duplicateName(let name):
            "a second machine named \"\(name)\""
        }
    }
}
