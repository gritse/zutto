//
//  RemoteMachineProblem.swift
//  Zutto
//

import Foundation

/// Something in `remotes.json` that was left out when the file was read. The rest of
/// the file was still read.
///
/// A machine is told by its position in the list, counted from 1, as long as it has no
/// name it can be told by.
nonisolated enum RemoteMachineProblem: Equatable, Sendable {
    /// A field Zutto does not know: a typing mistake, such as `enable`, or one a newer
    /// Zutto reads. What it is a field of was still read.
    ///
    /// - Parameter position: Which machine the field is in, or `nil` for a field at the
    ///   top of the file.
    case unknownField(String, position: Int?)

    /// An entry of the list that is no machine: it is not an object, a field it needs
    /// is missing or has the wrong kind of value, or its name is not one a machine can have.
    case unreadableEntry(position: Int, reason: RemoteMachineEntry.Rejection)

    /// A machine whose destination did not pass the check.
    case badDestination(machine: String, RemoteDestination.Rejection)

    /// A machine named as an earlier one in the list is. The earlier one was kept.
    case duplicateName(String)

    /// Whether a machine the person wrote is missing from the list because of it, under
    /// a name that nothing else in the list has.
    var leavesOutAMachine: Bool {
        switch self {
        case .unreadableEntry, .badDestination: true
        case .unknownField, .duplicateName: false
        }
    }

    /// What was left out, in words that follow "Ignored in remotes.json:", in the log
    /// and where the window lists them.
    var message: String {
        switch self {
        case .unknownField(let field, nil):
            String(localized: "the field \"\(Self.shown(field))\" at the top of the file, which Zutto does not know")

        case .unknownField(let field, let position?):
            String(localized: "the field \"\(Self.shown(field))\" of machine \(position), which Zutto does not know")

        case .unreadableEntry(let position, let reason):
            Self.message(forMachine: position, leftOutFor: reason)

        case .badDestination(let machine, .empty):
            String(localized: "the machine \"\(machine)\", whose destination is empty")

        case .badDestination(let machine, .startsWithDash):
            String(localized: "the machine \"\(machine)\", whose destination starts with \"-\" and would be an option to ssh")

        case .badDestination(let machine, .hasBlankOrControlCharacter):
            String(localized: "the machine \"\(machine)\", whose destination has a blank or a control character in it")

        case .duplicateName(let name):
            String(localized: "a second machine named \"\(name)\"")
        }
    }

    /// How much of an unknown field's name a line of the log carries.
    private static let shownFieldLength = 40

    /// The kinds of character an unknown field's name is not logged with as written.
    private static let hiddenInALine: Set<Unicode.GeneralCategory> = [.control, .format, .lineSeparator, .paragraphSeparator]

    /// An entry of the list that is no machine, with why. Each is a sentence of its
    /// own, so that it can be worded whole in another language.
    private static func message(forMachine position: Int, leftOutFor rejection: RemoteMachineEntry.Rejection) -> String {
        switch rejection {
        case .notAnObject:
            String(localized: "machine \(position), which is not an object")

        case .noName:
            String(localized: "machine \(position), which has no name")

        case .nameNotText:
            String(localized: "machine \(position), which has a name that is not text")

        case .noDestination:
            String(localized: "machine \(position), which has no destination")

        case .destinationNotText:
            String(localized: "machine \(position), which has a destination that is not text")

        case .enabledNotBool:
            String(localized: "machine \(position), which has an \"enabled\" that is neither true nor false")

        case .emptyName:
            String(localized: "machine \(position), which has an empty name")

        case .badCharacterInName:
            String(localized: "machine \(position), which has a line break or a control character in its name")

        case .kindNotText:
            String(localized: "machine \(position), which has a \"kind\" that is not text")

        case .unknownKind(let kind):
            String(localized: "machine \(position), whose \"kind\" \"\(shown(kind))\" is neither \"mac\" nor \"linux\"")
        }
    }

    /// The name of an unknown field as one line of the log can carry it. Whoever wrote
    /// the file chose the name, and nothing checked it: a character that would break
    /// the line or hide part of it is written as its number, and a long name is cut.
    /// A machine's name is written as it is. It was checked for less than this when it
    /// was read: it has no line break and no control character in it, and none of the
    /// characters that show nothing at its start or its end. One inside it is written.
    private static func shown(_ field: String) -> String {
        var shown = ""

        for scalar in field.unicodeScalars.prefix(shownFieldLength) {
            if hiddenInALine.contains(scalar.properties.generalCategory) {
                shown += "\\u{\(String(scalar.value, radix: 16, uppercase: true))}"
            } else {
                shown.unicodeScalars.append(scalar)
            }
        }

        return field.unicodeScalars.count > shownFieldLength ? shown + "…" : shown
    }
}
